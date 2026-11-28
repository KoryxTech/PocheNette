import Foundation
import CryptoKit
import GoogleSignIn

/// appDataFolder is shared by the Android/iOS OAuth clients of the PocheNette project.
/// Google manages its credentials; this transport never stores access tokens.
final class DriveCloud {
    private static let settings = UserDefaults(suiteName: "pochenette_backup")!
    enum Failure: Error, Equatable { case authorizationRequired, network, invalidResponse, verificationFailed }
    private static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private static func encoded(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }

    static func configure(account: String, email: String, client: String) throws {
        guard !account.isEmpty, !email.isEmpty, !client.isEmpty else { throw Failure.authorizationRequired }
        let changed = settings.string(forKey: "driveAccountId") != account || settings.string(forKey: "provider") != "drive"
        if changed {
            BackupFiles.shared.setAutomatic(false)
            settings.removeObject(forKey: "published")
            settings.removeObject(forKey: "lastCopyAt")
        }
        settings.set("drive", forKey: "provider")
        settings.set(account, forKey: "driveAccountId")
        settings.set(email, forKey: "driveEmail")
        settings.set(client, forKey: "driveIosClientId")
        if settings.string(forKey: "deviceId") == nil { settings.set(UUID().uuidString, forKey: "deviceId") }
        settings.removeObject(forKey: "lastError")
    }

    static func disconnect() {
        BackupFiles.shared.setAutomatic(false)
        for key in ["driveAccountId", "driveEmail", "driveIosClientId", "published", "lastCopyAt", "lastError"] { settings.removeObject(forKey: key) }
        settings.set("folder", forKey: "provider")
    }

    // Called only on BackupFiles.queue, never on the main thread.
    private static func accessToken() throws -> String {
        guard let account = settings.string(forKey: "driveAccountId"), let client = settings.string(forKey: "driveIosClientId") else { throw Failure.authorizationRequired }
        let completed = DispatchSemaphore(value: 0)
        var outcome: Result<String, Error> = .failure(Failure.authorizationRequired)
        DispatchQueue.main.async {
            let signIn = GIDSignIn.sharedInstance
            signIn.configuration = GIDConfiguration(clientID: client)
            func refresh(_ user: GIDGoogleUser?) {
                guard let user = user, user.userID == account else { completed.signal(); return }
                user.refreshTokensIfNeeded { refreshed, error in
                    if let refreshed = refreshed, error == nil, refreshed.userID == account {
                        outcome = .success(refreshed.accessToken.tokenString)
                    }
                    completed.signal()
                }
            }
            if let user = signIn.currentUser { refresh(user) }
            else { signIn.restorePreviousSignIn { user, _ in refresh(user) } }
        }
        guard completed.wait(timeout: .now() + 45) == .success else { throw Failure.authorizationRequired }
        return try outcome.get()
    }

    private static func request(_ method: String, _ path: String, token: String, metadata: [String: Any]? = nil, payload: Data? = nil) throws -> Data {
        var request = URLRequest(url: URL(string: "https://www.googleapis.com\(path)")!)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let payload = payload, let metadata = metadata {
            let boundary = "pochenette-\(UUID().uuidString)"
            request.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            var body = Data("--\(boundary)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8)
            body.append(try JSONSerialization.data(withJSONObject: metadata))
            body.append(Data("\r\n--\(boundary)\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
            body.append(payload)
            body.append(Data("\r\n--\(boundary)--\r\n".utf8))
            request.httpBody = body
        }
        let completed = DispatchSemaphore(value: 0)
        var outcome: Result<Data, Error> = .failure(Failure.network)
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            defer { completed.signal() }
            if let error = error { outcome = .failure(error); return }
            guard let response = response as? HTTPURLResponse else { return }
            if response.statusCode == 401 || response.statusCode == 403 { outcome = .failure(Failure.authorizationRequired); return }
            guard (200...299).contains(response.statusCode), let data = data, data.count <= 32 * 1024 * 1024 else { return }
            outcome = .success(data)
        }
        task.resume()
        guard completed.wait(timeout: .now() + 65) == .success else { task.cancel(); throw Failure.network }
        return try outcome.get()
    }

    private static func list(_ token: String, query: String) throws -> [[String: Any]] {
        var files: [[String: Any]] = []
        var page: String?
        var visited = Set<String>()
        repeat {
            let q = "trashed = false and appProperties has { key='pochenetteBackup' and value='1' } and (\(query))"
            var path = "/drive/v3/files?spaces=appDataFolder&pageSize=100&orderBy=createdTime%20desc&fields=\(encoded("nextPageToken,files(id,name,size,createdTime,appProperties)"))&q=\(encoded(q))"
            if let page = page { path += "&pageToken=\(encoded(page))" }
            guard let body = try JSONSerialization.jsonObject(with: request("GET", path, token: token)) as? [String: Any] else { throw Failure.invalidResponse }
            files.append(contentsOf: body["files"] as? [[String: Any]] ?? [])
            page = body["nextPageToken"] as? String
            if let page = page { guard visited.insert(page).inserted && visited.count <= 100 else { throw Failure.invalidResponse } }
        } while page != nil
        return files
    }

    static func publish(name: String, bytes: Data, token provided: String?) throws {
        guard let account = settings.string(forKey: "driveAccountId"), let device = settings.string(forKey: "deviceId"), UUID(uuidString: device) != nil else { throw Failure.authorizationRequired }
        let token = try provided ?? accessToken()
        let hash = digest(bytes)
        var identifier: String?
        for copy in try list(token, query: "name = '\(name)'") {
            guard let props = copy["appProperties"] as? [String: String], props["sha256"] == hash, let id = copy["id"] as? String else { continue }
            let stored = try request("GET", "/drive/v3/files/\(encoded(id))?alt=media", token: token)
            if digest(stored) == hash { identifier = id; break }
        }
        if identifier == nil {
            let metadata: [String: Any] = ["name": name, "mimeType": "application/octet-stream", "parents": ["appDataFolder"], "appProperties": ["pochenetteBackup": "1", "sha256": hash, "platform": "ios", "deviceId": device]]
            guard let created = try JSONSerialization.jsonObject(with: request("POST", "/upload/drive/v3/files?uploadType=multipart&fields=id,size", token: token, metadata: metadata, payload: bytes)) as? [String: Any], let id = created["id"] as? String else { throw Failure.invalidResponse }
            identifier = id
            let stored = try request("GET", "/drive/v3/files/\(encoded(id))?alt=media", token: token)
            guard stored.count == bytes.count, digest(stored) == hash else { throw Failure.verificationFailed }
        }
        settings.set("drive:\(account):\(name)", forKey: "published")
        settings.set(ISO8601DateFormatter().string(from: Date()), forKey: "lastCopyAt")
        settings.removeObject(forKey: "lastError")
        // Cleanup is scoped to this installation and runs only after verification.
        if let copies = try? list(token, query: "appProperties has { key='deviceId' and value='\(device)' }") {
            let owned = copies.filter { copy in
                guard let name = copy["name"] as? String else { return false }
                return name.hasPrefix("PocheNette-") && name.hasSuffix(".pnbackup") && UUID(uuidString: String(name.dropFirst(11).dropLast(9))) != nil && copy["id"] as? String != identifier
            }
            for old in owned.dropFirst(6) {
                if let id = old["id"] as? String { _ = try? request("DELETE", "/drive/v3/files/\(encoded(id))", token: token) }
            }
        }
    }
}
