import CryptoKit
import Foundation

/// The user's own key pair for sharing without passwords (X25519 key agreement).
///
/// The private half never leaves the device (the app keeps it in the Keychain); the public
/// half is handed out as a `PublicKeyCard`. Files encrypted *for* someone are opened with their
/// private key, so no password has to be sent along.
public struct IdentityKey: Sendable {
    private let privateKey: Curve25519.KeyAgreement.PrivateKey

    public static func generate() -> IdentityKey {
        IdentityKey(privateKey: Curve25519.KeyAgreement.PrivateKey())
    }

    private init(privateKey: Curve25519.KeyAgreement.PrivateKey) {
        self.privateKey = privateKey
    }

    /// Restores a key saved with `rawRepresentation`.
    public init(rawRepresentation: Data) throws {
        do {
            privateKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: rawRepresentation)
        } catch {
            throw EncryptionError.invalidPublicKey
        }
    }

    /// The 32 secret bytes, for the Keychain only.
    public var rawRepresentation: Data { privateKey.rawRepresentation }

    func sharedSecret(with other: Curve25519.KeyAgreement.PublicKey) throws -> SharedSecret {
        try privateKey.sharedSecretFromKeyAgreement(with: other)
    }

    public var publicCard: PublicKeyCard {
        PublicKeyCard(validatedKey: privateKey.publicKey.rawRepresentation)
    }
}

/// Someone's public key as one short line of text, safe to send anywhere:
/// `pxkey1:` followed by the 32-byte key in URL-safe base64 (43 characters).
public struct PublicKeyCard: Equatable, Hashable, Sendable {
    public static let prefix = "pxkey1:"

    /// The raw X25519 public key.
    public let rawKey: Data

    fileprivate init(validatedKey: Data) {
        rawKey = validatedKey
    }

    /// Finds the first `pxkey1:` key in `text`, so a whole pasted message works.
    public init(text: String) throws {
        guard let start = text.range(of: Self.prefix) else { throw EncryptionError.invalidPublicKey }
        let encoded = text[start.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        guard let data = Self.decodeBase64URL(String(encoded)),
              data.count == 32,
              (try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: data)) != nil else {
            throw EncryptionError.invalidPublicKey
        }
        rawKey = data
    }

    public var text: String {
        Self.prefix + rawKey.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Twenty hex digits in five groups ("3F2A 9C01 …"): read aloud or compared side by side to
    /// make sure a key really is the other person's, not one swapped in on the way.
    public var fingerprint: String {
        let digest = SHA256.hash(data: Data(Self.prefix.utf8) + rawKey)
        let hex = digest.prefix(10).map { String(format: "%02X", $0) }.joined()
        return stride(from: 0, to: hex.count, by: 4).map { offset in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            return String(hex[start..<hex.index(start, offsetBy: 4)])
        }.joined(separator: " ")
    }

    private static func decodeBase64URL(_ text: String) -> Data? {
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}
