import Foundation
import CryptoKit

// Identical AES-GCM envelope and authenticated data on iOS and Android.
enum BackupCipher {
    static let aad = Data("pochenette-backup-v1".utf8)

    static func seal(_ clear: Data, key: Data) throws -> (nonce: Data, mac: Data, data: Data) {
        guard key.count == 32, clear.count <= 16 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
        let box = try AES.GCM.seal(clear, using: SymmetricKey(data: key), authenticating: aad)
        return (box.nonce.withUnsafeBytes { Data($0) }, box.tag, box.ciphertext)
    }

    static func open(_ data: Data, nonce: Data, mac: Data, key: Data) throws -> Data {
        guard key.count == 32, nonce.count == 12, mac.count == 16, data.count <= 16 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: data, tag: mac)
        return try AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: aad)
    }
}
