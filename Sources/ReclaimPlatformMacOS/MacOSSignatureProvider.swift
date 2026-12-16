import CryptoKit
import Foundation
import PlatformAbstraction

/// Ed25519 signature verification and signing helper backed by `CryptoKit`.
public struct MacOSSignatureProvider: SignatureProvider, Sendable {
    public init() {}

    public func verifyEd25519(signatureBase64: String, publicKeyBase64: String, message: Data) -> Bool {
        guard let publicKeyData = Data(base64Encoded: publicKeyBase64),
              let signatureData = Data(base64Encoded: signatureBase64)
        else {
            return false
        }

        do {
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
            return publicKey.isValidSignature(signatureData, for: message)
        } catch {
            return false
        }
    }

    /// Signs `message` using a base64-encoded raw Ed25519 private key and returns a base64 signature.
    public static func signEd25519(privateKeyBase64: String, message: Data) throws -> String {
        guard let privateKeyData = Data(base64Encoded: privateKeyBase64) else {
            throw PlatformError.operationFailed(message: "Invalid base64 Ed25519 private key")
        }

        do {
            let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: privateKeyData)
            let signature = try privateKey.signature(for: message)
            return signature.base64EncodedString()
        } catch {
            throw PlatformError.operationFailed(message: "Failed to sign message with Ed25519 key: \(error.localizedDescription)")
        }
    }

    /// Generates a new Ed25519 key pair encoded as raw base64 strings.
    public static func generateKeyPairBase64() -> (privateKeyBase64: String, publicKeyBase64: String) {
        let privateKey = Curve25519.Signing.PrivateKey()
        return (
            privateKeyBase64: privateKey.rawRepresentation.base64EncodedString(),
            publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString()
        )
    }
}
