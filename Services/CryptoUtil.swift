import CryptoKit
import Foundation

enum CryptoUtil {

    /// AES-256-GCM 加密，返回 combined data 的 Base64 字符串
    static func encrypt(plaintext: String, key: SymmetricKey) -> String? {
        guard let data = plaintext.data(using: .utf8) else { return nil }
        do {
            let sealed = try AES.GCM.seal(data, using: key)
            guard let combined = sealed.combined else { return nil }
            return combined.base64EncodedString()
        } catch {
            return nil
        }
    }

    /// AES-256-GCM 解密
    static func decrypt(base64: String, key: SymmetricKey) -> String? {
        guard let combined = Data(base64Encoded: base64) else { return nil }
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            let decrypted = try AES.GCM.open(box, using: key)
            return String(data: decrypted, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
