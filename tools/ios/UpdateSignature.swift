import CryptoKit
import Foundation

// Both network and offline paths verify the same bytes, never a server-selected scope.
enum UpdateSignature {
    static func accepts(_ unsigned: String, encoded: String, key: P256.Signing.PublicKey) -> Bool {
        guard let raw = Data(base64Encoded: encoded), raw.count == 64,
              raw.base64EncodedString() == encoded,
              let signature = try? P256.Signing.ECDSASignature(rawRepresentation: raw)
        else { return false }
        let id = SceneBuild.applicationID
        let message = id.isEmpty ? unsigned : "BEP1:\(id):\(unsigned)"
        return key.isValidSignature(signature, for: Data(message.utf8))
    }
}
