import CommonCrypto
import CryptoKit
import Foundation

/// Identifies the password-based key derivation function stored in a file header.
public enum KDFAlgorithm: UInt8, Sendable {
    case pbkdf2SHA256 = 1
    /// PBKDF2 of the password, then HKDF with the keyfile's digest: both are needed.
    case pbkdf2SHA256Keyfile = 2
    /// No password: X25519 between a one-off sender key (in the header) and the recipient's
    /// key, then HKDF. Only the recipient's private key opens the file.
    case x25519Recipient = 3
}

/// Everything needed to re-derive the same key from the same password.
public struct KeyDerivationParameters: Equatable, Sendable {
    /// OWASP 2023 recommendation for PBKDF2-HMAC-SHA256.
    public static let defaultIterations: UInt32 = 600_000
    /// Upper bound accepted when reading files, so a crafted header cannot hang the app.
    public static let maximumIterations: UInt32 = 50_000_000
    public static let saltLength = 16

    public let algorithm: KDFAlgorithm
    public let iterations: UInt32
    public let salt: Data
    /// `x25519Recipient` only: the sender's one-off public key (32 bytes), stored in the header.
    public let ephemeralPublicKey: Data?

    public init(algorithm: KDFAlgorithm = .pbkdf2SHA256, iterations: UInt32, salt: Data, ephemeralPublicKey: Data? = nil) {
        self.algorithm = algorithm
        self.iterations = iterations
        self.salt = salt
        self.ephemeralPublicKey = ephemeralPublicKey
    }

    /// Fresh parameters with a random salt.
    public static func random(
        iterations: UInt32 = defaultIterations,
        algorithm: KDFAlgorithm = .pbkdf2SHA256
    ) -> KeyDerivationParameters {
        KeyDerivationParameters(algorithm: algorithm, iterations: iterations, salt: SecureRandom.bytes(count: saltLength))
    }

    func with(algorithm: KDFAlgorithm) -> KeyDerivationParameters {
        KeyDerivationParameters(algorithm: algorithm, iterations: iterations, salt: salt, ephemeralPublicKey: ephemeralPublicKey)
    }
}

/// Turns a password into a 256-bit symmetric key.
public protocol KeyDeriving: Sendable {
    /// The algorithm new files are written with.
    var algorithm: KDFAlgorithm { get }
    func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey
    /// Parameters for a new file (random salt; a sender key for recipients).
    func newParameters(iterations: UInt32) -> KeyDerivationParameters
}

extension KeyDeriving {
    public var algorithm: KDFAlgorithm { .pbkdf2SHA256 }

    public func newParameters(iterations: UInt32) -> KeyDerivationParameters {
        .random(iterations: iterations, algorithm: algorithm)
    }
}

/// PBKDF2-HMAC-SHA256 via CommonCrypto.
public struct PBKDF2KeyDeriver: KeyDeriving {
    private static let keyByteCount = 32

    public init() {}

    public func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }
        switch parameters.algorithm {
        case .pbkdf2SHA256: break
        case .pbkdf2SHA256Keyfile: throw EncryptionError.keyfileRequired
        case .x25519Recipient: throw EncryptionError.encryptedForAPerson
        }

        // Normalise so "é" typed two different ways yields the same key.
        var passwordBytes = Array(password.precomposedStringWithCanonicalMapping.utf8)
        let salt = Array(parameters.salt)
        var derived = [UInt8](repeating: 0, count: Self.keyByteCount)
        // Wipe our copies of the secret on every path, including failures. (The `String` itself
        // cannot be wiped — see SECURITY.md.)
        defer {
            SecureWipe.wipe(&passwordBytes)
            SecureWipe.wipe(&derived)
        }

        let status = passwordBytes.withUnsafeBufferPointer { passwordBuffer in
            passwordBuffer.withMemoryRebound(to: Int8.self) { passwordChars in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordChars.baseAddress, passwordChars.count,
                    salt, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    parameters.iterations,
                    &derived, derived.count
                )
            }
        }
        guard status == Int32(kCCSuccess) else { throw EncryptionError.keyDerivationFailed }
        // SymmetricKey copies the bytes into CryptoKit's own storage, which it zeroes on release.
        return SymmetricKey(data: derived)
    }
}

/// Password *and* keyfile: the password goes through PBKDF2 as usual, then HKDF mixes in the
/// keyfile's SHA-256 digest. Without the keyfile the password alone is useless, and vice versa.
///
/// Files written without a keyfile still open with this deriver (the keyfile is simply not
/// needed), so choosing a keyfile "just in case" never locks the user out of older files.
public struct KeyfileKeyDeriver: KeyDeriving {
    private static let info = Data("ProEncrypter keyfile v1".utf8)

    private let keyfile: Keyfile
    private let base: KeyDeriving

    public init(keyfile: Keyfile, base: KeyDeriving = PBKDF2KeyDeriver()) {
        self.keyfile = keyfile
        self.base = base
    }

    public var algorithm: KDFAlgorithm { .pbkdf2SHA256Keyfile }

    public func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        guard parameters.algorithm == .pbkdf2SHA256Keyfile else {
            return try base.deriveKey(from: password, parameters: parameters)
        }
        let passwordKey = try base.deriveKey(from: password, parameters: parameters.with(algorithm: .pbkdf2SHA256))
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: passwordKey,
            salt: keyfile.digest,
            info: Self.info,
            outputByteCount: 32
        )
    }
}

/// The deriver for an optional keyfile: with one, files need both secrets; without, the password.
public func keyDeriver(keyfile: Keyfile?, base: KeyDeriving = PBKDF2KeyDeriver()) -> KeyDeriving {
    keyfile.map { KeyfileKeyDeriver(keyfile: $0, base: base) } ?? base
}

// MARK: - Encrypting for a person

/// Encrypts for the holder of `recipient`'s private key; no password is involved.
///
/// One sender key pair is made per deriver (per batch). Each file still gets its own key,
/// because HKDF also takes the file's random salt.
public struct RecipientKeyDeriver: KeyDeriving {
    /// What `FileEncryptor` and `FileDecryptor` are given as the password: they require one,
    /// but these derivers ignore it.
    public static let placeholderPassword = "x25519"

    private let recipient: Curve25519.KeyAgreement.PublicKey
    private let senderKey = Curve25519.KeyAgreement.PrivateKey()

    public init(recipient card: PublicKeyCard) throws {
        recipient = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: card.rawKey)
    }

    public var algorithm: KDFAlgorithm { .x25519Recipient }

    public func newParameters(iterations: UInt32) -> KeyDerivationParameters {
        KeyDerivationParameters(
            algorithm: .x25519Recipient,
            iterations: 1,
            salt: SecureRandom.bytes(count: KeyDerivationParameters.saltLength),
            ephemeralPublicKey: senderKey.publicKey.rawRepresentation
        )
    }

    public func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        guard parameters.algorithm == .x25519Recipient,
              parameters.ephemeralPublicKey == senderKey.publicKey.rawRepresentation else {
            throw EncryptionError.keyDerivationFailed
        }
        return try RecipientKeyAgreement.fileKey(
            shared: senderKey.sharedSecretFromKeyAgreement(with: recipient),
            parameters: parameters,
            recipient: recipient.rawRepresentation
        )
    }
}

/// Opens files encrypted for this identity; any other file is passed to `base` (a password).
public struct IdentityKeyDeriver: KeyDeriving {
    private let identity: IdentityKey
    private let base: KeyDeriving

    public init(identity: IdentityKey, base: KeyDeriving = PBKDF2KeyDeriver()) {
        self.identity = identity
        self.base = base
    }

    public var algorithm: KDFAlgorithm { base.algorithm }

    public func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        guard parameters.algorithm == .x25519Recipient else {
            return try base.deriveKey(from: password, parameters: parameters)
        }
        guard let ephemeral = parameters.ephemeralPublicKey,
              let sender = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: ephemeral) else {
            throw EncryptionError.corruptedFile
        }
        return try RecipientKeyAgreement.fileKey(
            shared: identity.sharedSecret(with: sender),
            parameters: parameters,
            recipient: identity.publicCard.rawKey
        )
    }
}

/// The one HKDF both sides use: bound to the salt, the sender key and the recipient key.
enum RecipientKeyAgreement {
    private static let info = Data("ProEncrypter recipient v1".utf8)

    static func fileKey(shared: SharedSecret, parameters: KeyDerivationParameters, recipient: Data) throws -> SymmetricKey {
        guard let ephemeral = parameters.ephemeralPublicKey else { throw EncryptionError.corruptedFile }
        return shared.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: parameters.salt,
            sharedInfo: info + ephemeral + recipient,
            outputByteCount: 32
        )
    }
}
