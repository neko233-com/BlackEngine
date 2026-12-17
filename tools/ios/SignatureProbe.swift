import CryptoKit
import Foundation

// Executed on the build Mac only. Not linked into Player.
@main
struct SignatureProbe {
    static func main() throws {
        let signer = P256.Signing.PrivateKey()
        let id = SceneBuild.applicationID
        let other = id == "org.example.foreign" ? "org.example.other" : "org.example.foreign"
        for kind in 1...5 {
            let body = "BE\(kind):2147483647:" + String(repeating: "a", count: 64)
            for scope in Set([id, other, ""]) {
                let prefix = scope.isEmpty ? "" : "BEP1:" + scope + ":"
                let sig = try signer.signature(for: Data((prefix + body).utf8)).rawRepresentation.base64EncodedString()
                let accepted = UpdateSignature.accepts(body, encoded: sig, key: signer.publicKey)
                precondition(accepted == (scope == id), "Wrong domain for BE\(kind)")
                precondition(!UpdateSignature.accepts(body + "0", encoded: sig, key: signer.publicKey))
                precondition(!UpdateSignature.accepts(body, encoded: sig + "\n", key: signer.publicKey))
            }
        }
        print("PASS CryptoKit BE1–BE5 signature domains")
    }
}
