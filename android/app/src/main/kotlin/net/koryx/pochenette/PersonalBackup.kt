package net.koryx.pochenette

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.work.*
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.time.Instant
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

object BackupFiles {
    private val pattern = Regex("PocheNette-[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\\.pnbackup")
    private const val maxBytes = 32 * 1024 * 1024
    private fun prefs(context: Context) = context.getSharedPreferences("pochenette_backup", Context.MODE_PRIVATE)

    fun status(context: Context): Map<String, Any?> {
        val p = prefs(context)
        return mapOf("folderName" to p.getString("folderName", null), "automatic" to p.getBoolean("automatic", false), "lastCopyAt" to p.getString("lastCopyAt", null), "lastError" to p.getString("lastError", null), "provider" to p.getString("provider", "folder"), "driveAccountId" to p.getString("driveAccountId", null), "driveEmail" to p.getString("driveEmail", null), "lastAttemptAt" to p.getString("lastAttemptAt", null))
    }

    @Synchronized
    fun setFolder(context: Context, uri: Uri, name: String) {
        check(prefs(context).edit().putString("folder", uri.toString()).putString("folderName", name).putString("provider", "folder").remove("published").commit())
    }

    fun setAutomatic(context: Context, enabled: Boolean) {
        check(prefs(context).edit().putBoolean("automatic", enabled).commit())
        val manager = WorkManager.getInstance(context)
        if (enabled) {
            val request = PeriodicWorkRequestBuilder<PersonalBackupWorker>(24, TimeUnit.HOURS)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).setRequiresBatteryNotLow(true).build())
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.MINUTES).build()
            manager.enqueueUniquePeriodicWork("pochenette-personal-backup", ExistingPeriodicWorkPolicy.UPDATE, request)
        } else {
            manager.cancelUniqueWork("pochenette-personal-backup")
            manager.cancelUniqueWork("pochenette-backup-upload")
        }
    }

    @Synchronized
    fun stage(context: Context, bytes: ByteArray, fingerprint: String) {
        require(bytes.size <= maxBytes)
        val p = prefs(context)
        if (p.getString("fingerprint", null) == fingerprint && p.getString("staged", null)?.let { File(context.filesDir, it).isFile } == true) return
        val name = "PocheNette-${UUID.randomUUID()}.pnbackup"
        val destination = File(context.filesDir, name)
        val temporary = File(context.filesDir, "$name.tmp")
        temporary.outputStream().use { output -> output.write(bytes); output.fdSyncIfPossible() }
        check(temporary.renameTo(destination)) { "Could not stage encrypted backup" }
        val previous = p.getString("staged", null)
        check(p.edit().putString("staged", name).putString("fingerprint", fingerprint).commit())
        if (previous != null && pattern.matches(previous)) File(context.filesDir, previous).delete()
        if (p.getBoolean("automatic", false)) {
            val work = OneTimeWorkRequestBuilder<PersonalBackupWorker>()
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS).build()
            WorkManager.getInstance(context).enqueueUniqueWork("pochenette-backup-upload", ExistingWorkPolicy.APPEND_OR_REPLACE, work)
        }
    }

    fun readLimited(input: java.io.InputStream): ByteArray {
        val output = java.io.ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val count = input.read(buffer)
            if (count < 0) return output.toByteArray()
            require(output.size() + count <= maxBytes) { "Backup too large" }
            output.write(buffer, 0, count)
        }
    }

    private fun java.io.OutputStream.fdSyncIfPossible() {
        if (this is java.io.FileOutputStream) fd.sync()
    }

    private fun documents(context: Context, tree: Uri): List<Pair<Uri, String>> {
        val parent = DocumentsContract.getTreeDocumentId(tree)
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent)
        val result = mutableListOf<Pair<Uri, String>>()
        context.contentResolver.query(children, arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1)
                if (pattern.matches(name)) result.add(DocumentsContract.buildDocumentUriUsingTree(tree, id) to name)
            }
        }
        return result
    }

    @Synchronized
    fun publish(context: Context, force: Boolean, accessToken: String? = null) {
        val p = prefs(context)
        if (!force && !p.getBoolean("automatic", false)) return
        val name = p.getString("staged", null) ?: return
        require(pattern.matches(name))
        val drive = p.getString("provider", "folder") == "drive"
        val publication = if (drive) "drive:${p.getString("driveAccountId", "")}:$name" else name
        if (!force && p.getString("published", null) == publication) return
        p.edit().putString("lastAttemptAt", Instant.now().toString()).commit()
        try {
        if (drive) {
            DriveCloud.publish(context, name, File(context.filesDir, name).readBytes(), accessToken)
            return
        }
        val tree = Uri.parse(p.getString("folder", null) ?: error("Choose a backup folder"))
        val bytes = File(context.filesDir, name).readBytes()
        val existing = documents(context, tree)
        val previous = existing.firstOrNull { it.second == name }?.first
        if (previous != null) {
            val priorBytes = context.contentResolver.openInputStream(previous)?.use { readLimited(it) }
            if (priorBytes != null && priorBytes.contentEquals(bytes)) {
                check(p.edit().putString("published", name).putString("lastCopyAt", Instant.now().toString()).remove("lastError").commit())
                return
            }
            // Only discard an incomplete copy of this staged version.
            check(DocumentsContract.deleteDocument(context.contentResolver, previous))
        }
        val document = DocumentsContract.createDocument(context.contentResolver, DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree)), "application/octet-stream", name)
            ?: error("The provider cannot create a backup")
            context.contentResolver.openOutputStream(document, "wt")?.use { it.write(bytes) } ?: error("Write access denied")
            val written = context.contentResolver.openInputStream(document)?.use { readLimited(it) } ?: error("Read access denied")
            check(MessageDigest.getInstance("SHA-256").digest(bytes).contentEquals(MessageDigest.getInstance("SHA-256").digest(written))) { "Backup verification failed" }
            check(p.edit().putString("published", name).putString("lastCopyAt", Instant.now().toString()).remove("lastError").commit())
            // Retention applies only after a complete, verified new copy exists.
            val older = documents(context, tree).filter { it.second != name }
            if (older.size > 6) {
                // Provider modification timestamps determine the oldest copies.
                val sorted = older.sortedByDescending { item ->
                    context.contentResolver.query(item.first, arrayOf(DocumentsContract.Document.COLUMN_LAST_MODIFIED), null, null, null)?.use { cursor -> if (cursor.moveToFirst()) cursor.getLong(0) else 0L } ?: 0L
                }
                sorted.drop(6).forEach { item -> runCatching { DocumentsContract.deleteDocument(context.contentResolver, item.first) } }
            }
        } catch (error: Exception) {
            p.edit().putString("lastError", if (error.message == "authorization-required") "authorization-required" else "backup-failed").commit()
            throw error
        }
    }
}

class PersonalBackupWorker(context: Context, parameters: WorkerParameters) : Worker(context, parameters) {
    override fun doWork(): Result = try {
        BackupFiles.publish(applicationContext, false)
        Result.success()
    } catch (_: Exception) { Result.retry() }
}

class BackupBridge(private val activity: FlutterFragmentActivity) {
    private val executor = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var operation = ""
    private var exportBytes: ByteArray? = null
    private val launcher = activity.registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { response ->
        val callback = pending
        val completedOperation = operation
        pending = null
        val uri = response.data?.data
        if (callback != null) {
            if (response.resultCode != Activity.RESULT_OK || uri == null) {
                exportBytes = null
                callback.success(if (completedOperation == "import") null else false)
            } else {
                val bytes = exportBytes
                exportBytes = null
                execute(callback) {
                    when (completedOperation) {
                        "folder" -> {
                            val permissions = response.data!!.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                            activity.contentResolver.takePersistableUriPermission(uri, permissions)
                            val document = DocumentsContract.buildDocumentUriUsingTree(uri, DocumentsContract.getTreeDocumentId(uri))
                            val name = activity.contentResolver.query(document, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else "Cloud" } ?: "Cloud"
                            BackupFiles.setFolder(activity, uri, name)
                            true
                        }
                        "export" -> { activity.contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes ?: error("Missing encrypted data")) } ?: error("Write access denied"); true }
                        "import" -> activity.contentResolver.openInputStream(uri)?.use { input ->
                            val data = BackupFiles.readLimited(input)
                            require(data.size <= 32 * 1024 * 1024) { "Backup too large" }
                            data
                        }
                        else -> null
                    }
                }
            }
        }
    }

    private fun execute(result: MethodChannel.Result, action: () -> Any?) {
        executor.execute {
            try { val value = action(); activity.runOnUiThread { result.success(value) } }
            catch (_: Exception) { activity.runOnUiThread { result.error("BACKUP", "Could not access the selected backup provider", null) } }
        }
    }

    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(BackupFiles.status(activity))
            "stage" -> execute(result) { BackupFiles.stage(activity, call.argument<ByteArray>("bytes")!!, call.argument<String>("fingerprint")!!); null }
            "publish" -> execute(result) {
                val args = call.arguments as? Map<*, *>
                BackupFiles.publish(activity, args?.get("force") == true || call.arguments == true, args?.get("accessToken") as? String)
                null
            }
            "configureDrive" -> execute(result) { DriveCloud.configure(activity, call.argument<String>("accountId")!!, call.argument<String>("email")!!); null }
            "disconnectDrive" -> execute(result) { DriveCloud.disconnect(activity); null }
            "recordFailure" -> { activity.getSharedPreferences("pochenette_backup", Context.MODE_PRIVATE).edit().putString("lastError", "stage-failed").putString("lastAttemptAt", Instant.now().toString()).apply(); result.success(null) }
            "setAutomatic" -> execute(result) { BackupFiles.setAutomatic(activity, call.arguments == true); null }
            "chooseFolder", "export", "import" -> {
                if (pending != null) { result.error("BUSY", "A file picker is already open", null); return }
                operation = when (call.method) { "chooseFolder" -> "folder"; else -> call.method }
                exportBytes = call.arguments as? ByteArray
                val intent = when (operation) {
                    "folder" -> Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
                    "export" -> Intent(Intent.ACTION_CREATE_DOCUMENT).setType("application/octet-stream").addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_TITLE, "PocheNette-${UUID.randomUUID()}.pnbackup")
                    else -> Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE)
                }
                pending = result
                try { launcher.launch(intent) } catch (_: Exception) { pending = null; result.error("PICKER", "No document provider available", null) }
            }
            else -> result.notImplemented()
        }
    }
}
