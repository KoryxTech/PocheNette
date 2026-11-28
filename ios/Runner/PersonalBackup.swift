import UIKit
import UniformTypeIdentifiers
import BackgroundTasks
import CryptoKit
import Security
import Flutter

final class SecureVault {
    private let service = "net.koryx.pochenette.vault"
    private let legacy = UserDefaults(suiteName: "pochenette_secure") ?? .standard

    func read(_ name: String) throws -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data { return String(data: data, encoding: .utf8) }
        guard status == errSecItemNotFound else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        guard let old = legacy.string(forKey: name) else { return nil }
        try write(name, old)
        return old
    }

    func write(_ name: String, _ value: String?) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name]
        var status: OSStatus
        if let value = value {
            let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if status == errSecItemNotFound { status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil) }
        } else {
            status = SecItemDelete(query as CFDictionary)
        }
        guard status == errSecSuccess || (value == nil && status == errSecItemNotFound) else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        legacy.removeObject(forKey: name)
    }
}

final class BackupFiles {
    static let shared = BackupFiles()
    static let taskIdentifier = "net.koryx.pochenette.backup"
    let queue = DispatchQueue(label: "net.koryx.pochenette.backup-files")
    private let settings = UserDefaults(suiteName: "pochenette_backup")!
    private let maximum = 32 * 1024 * 1024
    private let prefix = "PocheNette-"

    private func directory() throws -> URL {
        let path = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("EncryptedBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        var mutable = path
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try mutable.setResourceValues(values)
        return path
    }

    func status() -> [String: Any] {
        var result: [String: Any] = ["automatic": settings.bool(forKey: "automatic"), "provider": settings.string(forKey: "provider") ?? "folder"]
        for key in ["folderName", "lastCopyAt", "lastError", "driveAccountId", "driveEmail", "lastAttemptAt"] { if let value = settings.string(forKey: key) { result[key] = value } }
        return result
    }

    func setFolder(_ url: URL) throws {
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        defer { url.stopAccessingSecurityScopedResource() }
        let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        settings.set(bookmark, forKey: "folderBookmark")
        settings.set(url.lastPathComponent, forKey: "folderName")
        settings.set("folder", forKey: "provider")
        settings.removeObject(forKey: "published")
    }

    private func folder() throws -> URL {
        guard let bookmark = settings.data(forKey: "folderBookmark") else { throw CocoaError(.fileNoSuchFile) }
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale else { throw CocoaError(.fileReadNoPermission) }
        return url
    }

    func stage(_ bytes: Data, fingerprint: String) throws {
        guard bytes.count <= maximum else { throw CocoaError(.fileReadTooLarge) }
        let directory = try self.directory()
        if settings.string(forKey: "fingerprint") == fingerprint, let staged = settings.string(forKey: "staged"), FileManager.default.fileExists(atPath: directory.appendingPathComponent(staged).path) { return }
        let name = "\(prefix)\(UUID().uuidString).pnbackup"
        try bytes.write(to: directory.appendingPathComponent(name), options: .atomic)
        let previous = settings.string(forKey: "staged")
        settings.set(name, forKey: "staged")
        settings.set(fingerprint, forKey: "fingerprint")
        if let previous = previous { try? FileManager.default.removeItem(at: directory.appendingPathComponent(previous)) }
        if settings.bool(forKey: "automatic") {
            queue.async { try? self.publish(force: false) }
        }
    }

    func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, error: &coordinationError) { coordinated in
            result = Result {
                let handle = try FileHandle(forReadingFrom: coordinated)
                defer { try? handle.close() }
                var bytes = Data()
                while let chunk = try handle.read(upToCount: min(8192, maximum + 1 - bytes.count)), !chunk.isEmpty {
                    bytes.append(chunk)
                    guard bytes.count <= maximum else { throw CocoaError(.fileReadTooLarge) }
                }
                return bytes
            }
        }
        if let error = coordinationError { throw error }
        return try result.get()
    }

    func publish(force: Bool, accessToken: String? = nil) throws {
        if !force && !settings.bool(forKey: "automatic") { return }
        guard let name = settings.string(forKey: "staged") else { return }
        let drive = settings.string(forKey: "provider") == "drive"
        let publication = drive ? "drive:\(settings.string(forKey: "driveAccountId") ?? ""):\(name)" : name
        if !force && settings.string(forKey: "published") == publication { return }
        settings.set(ISO8601DateFormatter().string(from: Date()), forKey: "lastAttemptAt")
        do {
            if drive {
                let bytes = try Data(contentsOf: directory().appendingPathComponent(name))
                try DriveCloud.publish(name: name, bytes: bytes, token: accessToken)
                return
            }
            let folder = try self.folder()
            guard folder.startAccessingSecurityScopedResource() else { throw CocoaError(.fileWriteNoPermission) }
            defer { folder.stopAccessingSecurityScopedResource() }
            let bytes = try Data(contentsOf: directory().appendingPathComponent(name))
            let destination = folder.appendingPathComponent(name)
            var coordinationError: NSError?
            var writeError: Error?
            NSFileCoordinator().coordinate(writingItemAt: destination, options: .forReplacing, error: &coordinationError) { url in
                do { try bytes.write(to: url, options: .atomic) } catch { writeError = error }
            }
            if let error = coordinationError ?? (writeError as NSError?) { throw error }
            let stored = try read(destination)
            guard SHA256.hash(data: stored) == SHA256.hash(data: bytes) else { throw CocoaError(.fileWriteUnknown) }
            settings.set(name, forKey: "published")
            settings.set(ISO8601DateFormatter().string(from: Date()), forKey: "lastCopyAt")
            settings.removeObject(forKey: "lastError")
            let copies = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
                .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "pnbackup" && UUID(uuidString: String($0.deletingPathExtension().lastPathComponent.dropFirst(prefix.count))) != nil && $0.lastPathComponent != name }
                .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            for old in copies.dropFirst(6) { try? FileManager.default.removeItem(at: old) }
        } catch {
            settings.set((error as? DriveCloud.Failure) == .authorizationRequired ? "authorization-required" : "backup-failed", forKey: "lastError")
            throw error
        }
    }

    func setAutomatic(_ enabled: Bool) {
        settings.set(enabled, forKey: "automatic")
        if enabled { schedule() } else { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier) }
    }

    func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskIdentifier, using: nil) { task in
            self.schedule()
            let operation = BlockOperation()
            operation.addExecutionBlock { [weak operation] in
                guard operation?.isCancelled == false else { task.setTaskCompleted(success: false); return }
                do { try self.publish(force: false); task.setTaskCompleted(success: operation?.isCancelled == false) }
                catch { task.setTaskCompleted(success: false) }
            }
            task.expirationHandler = { operation.cancel() }
            self.queue.async { operation.start() }
        }
        if settings.bool(forKey: "automatic") { schedule() }
    }

    private func schedule() {
        let request = BGProcessingTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 24 * 60 * 60)
        request.requiresNetworkConnectivity = true
        try? BGTaskScheduler.shared.submit(request)
    }
}

final class BackupBridge: NSObject, UIDocumentPickerDelegate {
    private var pending: FlutterResult?
    private var operation = ""
    private var exportFile: URL?
    private let files = BackupFiles.shared

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "cryptoSeal", "cryptoOpen":
            guard let args = call.arguments as? [String: Any],
                  let key = args["key"] as? FlutterStandardTypedData,
                  key.data.count == 32 else {
                result(FlutterError(code: "CRYPTO_INPUT", message: "Invalid key", details: nil)); return
            }
            files.queue.async {
                do {
                    let value: Any
                    if call.method == "cryptoSeal" {
                        guard let clear = args["clear"] as? FlutterStandardTypedData, clear.data.count <= 16 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
                        let box = try BackupCipher.seal(clear.data, key: key.data)
                        value = ["nonce": FlutterStandardTypedData(bytes: box.nonce), "mac": FlutterStandardTypedData(bytes: box.mac), "data": FlutterStandardTypedData(bytes: box.data)]
                    } else {
                        guard let nonce = args["nonce"] as? FlutterStandardTypedData, nonce.data.count == 12,
                              let mac = args["mac"] as? FlutterStandardTypedData, mac.data.count == 16,
                              let data = args["data"] as? FlutterStandardTypedData, data.data.count <= 16 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
                        value = FlutterStandardTypedData(bytes: try BackupCipher.open(data.data, nonce: nonce.data, mac: mac.data, key: key.data))
                    }
                    DispatchQueue.main.async { result(value) }
                } catch {
                    DispatchQueue.main.async { result(FlutterError(code: "CRYPTO_AUTH", message: "Invalid key or encrypted backup", details: nil)) }
                }
            }
        case "status": result(files.status())
        case "stage":
            guard let args = call.arguments as? [String: Any], let bytes = args["bytes"] as? FlutterStandardTypedData, let fingerprint = args["fingerprint"] as? String else { result(FlutterError(code: "BACKUP", message: "Invalid encrypted payload", details: nil)); return }
            perform(result) { try self.files.stage(bytes.data, fingerprint: fingerprint); return nil }
        case "publish": perform(result) {
            let args = call.arguments as? [String: Any]
            try self.files.publish(force: args?["force"] as? Bool == true || call.arguments as? Bool == true, accessToken: args?["accessToken"] as? String)
            return nil
        }
        case "configureDrive": perform(result) {
            guard let args = call.arguments as? [String: String], let account = args["accountId"], let email = args["email"], let client = args["iosClientId"] else { throw DriveCloud.Failure.authorizationRequired }
            try DriveCloud.configure(account: account, email: email, client: client)
            return nil
        }
        case "disconnectDrive": perform(result) { DriveCloud.disconnect(); return nil }
        case "recordFailure":
            UserDefaults(suiteName: "pochenette_backup")!.set("stage-failed", forKey: "lastError")
            result(nil)
        case "setAutomatic": files.setAutomatic(call.arguments as? Bool == true); result(nil)
        case "chooseFolder", "export", "import":
            guard pending == nil else { result(FlutterError(code: "BUSY", message: "A file picker is already open", details: nil)); return }
            do {
                let picker: UIDocumentPickerViewController
                switch call.method {
                case "chooseFolder": picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
                case "export":
                    guard let bytes = call.arguments as? FlutterStandardTypedData else { throw CocoaError(.fileReadCorruptFile) }
                    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("PocheNette-\(UUID().uuidString).pnbackup")
                    try bytes.data.write(to: temporary, options: .atomic)
                    exportFile = temporary
                    picker = UIDocumentPickerViewController(forExporting: [temporary], asCopy: true)
                default: picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: false)
                }
                guard var presenter = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { throw CocoaError(.userCancelled) }
                while let top = presenter.presentedViewController { presenter = top }
                pending = result
                operation = call.method
                picker.delegate = self
                presenter.present(picker, animated: true)
            } catch { result(FlutterError(code: "PICKER", message: "Could not open the document picker", details: nil)) }
        default: result(FlutterMethodNotImplemented)
        }
    }

    private func perform(_ result: @escaping FlutterResult, _ action: @escaping () throws -> Any?) {
        files.queue.async {
            do { let value = try action(); DispatchQueue.main.async { result(value) } }
            catch { DispatchQueue.main.async { result(FlutterError(code: "BACKUP", message: "Could not access the selected backup provider", details: nil)) } }
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let result = pending, let url = urls.first else { return }
        pending = nil
        switch operation {
        case "chooseFolder": perform(result) { try self.files.setFolder(url); return true }
        case "import": perform(result) { FlutterStandardTypedData(bytes: try self.files.read(url)) }
        default:
            if let temporary = exportFile { try? FileManager.default.removeItem(at: temporary) }
            exportFile = nil
            result(true)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        let result = pending
        pending = nil
        if let temporary = exportFile { try? FileManager.default.removeItem(at: temporary) }
        exportFile = nil
        result?(operation == "import" ? nil : false)
    }
}
