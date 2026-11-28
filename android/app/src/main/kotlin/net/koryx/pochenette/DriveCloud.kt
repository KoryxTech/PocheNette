package net.koryx.pochenette

import android.accounts.Account
import android.content.Context
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.Scope
import com.google.android.gms.tasks.Tasks
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit

/** Client-side Drive appData transport. Tokens are obtained from Google Play services, never persisted here. */
object DriveCloud {
    const val scope = "https://www.googleapis.com/auth/drive.appdata"
    private fun prefs(context: Context) = context.getSharedPreferences("pochenette_backup", Context.MODE_PRIVATE)
    private fun encode(value: String) = URLEncoder.encode(value, "UTF-8")
    private fun hash(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it.toInt() and 255) }

    fun configure(context: Context, accountId: String, email: String) {
        require(accountId.isNotBlank() && email.isNotBlank())
        val p = prefs(context)
        val changed = p.getString("driveAccountId", null) != accountId || p.getString("provider", null) != "drive"
        val editor = p.edit().putString("provider", "drive").putString("driveAccountId", accountId).putString("driveEmail", email).remove("lastError")
        if (changed) editor.putBoolean("automatic", false).remove("published").remove("lastCopyAt")
        if (p.getString("deviceId", null) == null) editor.putString("deviceId", UUID.randomUUID().toString())
        check(editor.commit())
        if (changed) BackupFiles.setAutomatic(context, false)
    }

    fun disconnect(context: Context) {
        BackupFiles.setAutomatic(context, false)
        val p = prefs(context)
        check(p.edit().putString("provider", "folder").remove("driveAccountId").remove("driveEmail").remove("published").remove("lastCopyAt").remove("lastError").commit())
    }

    fun token(context: Context): String {
        val email = prefs(context).getString("driveEmail", null) ?: error("authorization-required")
        val request = AuthorizationRequest.builder().setAccount(Account(email, "com.google"))
            .setRequestedScopes(listOf(Scope(scope))).build()
        val result = Tasks.await(Identity.getAuthorizationClient(context).authorize(request), 45, TimeUnit.SECONDS)
        check(!result.hasResolution()) { "authorization-required" }
        return result.accessToken ?: error("authorization-required")
    }

    private fun request(method: String, path: String, token: String, metadata: JSONObject? = null, payload: ByteArray? = null): ByteArray {
        val connection = URL("https://www.googleapis.com$path").openConnection() as HttpURLConnection
        connection.requestMethod = method
        connection.connectTimeout = 30000
        connection.readTimeout = 60000
        connection.setRequestProperty("Authorization", "Bearer $token")
        try {
            if (payload != null && metadata != null) {
                val boundary = "pochenette-${UUID.randomUUID()}"
                val start = ("--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n").toByteArray()
                val end = "\r\n--$boundary--\r\n".toByteArray()
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "multipart/related; boundary=$boundary")
                connection.setFixedLengthStreamingMode(start.size + payload.size + end.size)
                connection.outputStream.use { output -> output.write(start); output.write(payload); output.write(end) }
            }
            val status = connection.responseCode
            if (status == 401 || status == 403) error("authorization-required")
            check(status in 200..299) { "drive-http-$status" }
            return if (status == 204) ByteArray(0) else connection.inputStream.use { BackupFiles.readLimited(it) }
        } finally { connection.disconnect() }
    }

    private fun list(token: String, query: String): List<JSONObject> {
        val files = mutableListOf<JSONObject>()
        val pages = mutableSetOf<String>()
        var page: String? = null
        do {
            val parameters = "spaces=appDataFolder&pageSize=100&orderBy=createdTime%20desc&fields=${encode("nextPageToken,files(id,name,size,createdTime,appProperties)")}&q=${encode("trashed = false and appProperties has { key='pochenetteBackup' and value='1' } and ($query)")}" + (page?.let { "&pageToken=${encode(it)}" } ?: "")
            val body = JSONObject(String(request("GET", "/drive/v3/files?$parameters", token)))
            val rows = body.optJSONArray("files")
            if (rows != null) for (i in 0 until rows.length()) files.add(rows.getJSONObject(i))
            page = body.optString("nextPageToken").ifBlank { null }
            if (page != null) check(pages.add(page) && pages.size <= 100) { "invalid-response" }
        } while (page != null)
        return files
    }

    /** Caller serializes publishing with staging, including work scheduled by WorkManager. */
    fun publish(context: Context, name: String, bytes: ByteArray, accessToken: String?) {
        val p = prefs(context)
        val account = p.getString("driveAccountId", null) ?: error("authorization-required")
        val device = p.getString("deviceId", null) ?: error("authorization-required")
        require(Regex("[a-zA-Z0-9-]+").matches(device))
        val token = accessToken ?: token(context)
        val digest = hash(bytes)
        var id: String? = null
        for (copy in list(token, "name = '$name'")) {
            if (copy.optJSONObject("appProperties")?.optString("sha256") == digest) {
                val stored = request("GET", "/drive/v3/files/${encode(copy.getString("id"))}?alt=media", token)
                if (hash(stored) == digest) { id = copy.getString("id"); break }
            }
        }
        if (id == null) {
            val properties = JSONObject().put("pochenetteBackup", "1").put("sha256", digest).put("platform", "android").put("deviceId", device)
            val metadata = JSONObject().put("name", name).put("mimeType", "application/octet-stream").put("parents", org.json.JSONArray().put("appDataFolder")).put("appProperties", properties)
            val created = JSONObject(String(request("POST", "/upload/drive/v3/files?uploadType=multipart&fields=id,size", token, metadata, bytes)))
            id = created.getString("id")
            val stored = request("GET", "/drive/v3/files/${encode(id)}?alt=media", token)
            check(stored.size == bytes.size && hash(stored) == digest) { "verification-failed" }
        }
        check(p.edit().putString("published", "drive:$account:$name").putString("lastCopyAt", Instant.now().toString()).remove("lastError").commit())
        // Retain versions independently per installation: a new phone cannot erase the old phone's history.
        runCatching {
            val owned = list(token, "appProperties has { key='deviceId' and value='$device' }")
                .filter { Regex("PocheNette-[0-9a-fA-F-]{36}\\.pnbackup").matches(it.optString("name")) }
            owned.filter { it.optString("id") != id }.drop(6).forEach {
                request("DELETE", "/drive/v3/files/${encode(it.getString("id"))}", token)
            }
        }
    }
}
