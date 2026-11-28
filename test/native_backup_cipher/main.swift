import Foundation

let input = try JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile()) as! [String: String]
let key = Data(base64Encoded: input["key"]!)!
do {
    let output: [String: String]
    if CommandLine.arguments[1] == "seal" {
        let box = try BackupCipher.seal(Data(base64Encoded: input["clear"]!)!, key: key)
        output = ["nonce": box.nonce.base64EncodedString(), "mac": box.mac.base64EncodedString(), "data": box.data.base64EncodedString()]
    } else {
        let clear = try BackupCipher.open(Data(base64Encoded: input["data"]!)!, nonce: Data(base64Encoded: input["nonce"]!)!, mac: Data(base64Encoded: input["mac"]!)!, key: key)
        output = ["clear": clear.base64EncodedString()]
    }
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: output))
} catch { exit(1) }
