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
    /// As `x25519Recipient`, plus the sender's own key (My Key) in the agreement, so a file that
    /// opens proves who sent it. The sender's public key is sealed in the header for the recipient.
    case x25519SignedRecipient = 4

    /// Opened with a person's private key rather than a password.
    public var isRecipient: Bool { self == .x25519Recipient || self == .x25519SignedRecipient }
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
    /// Recipient files only: the sender's one-off public key (32 bytes), stored in the header.
    public let ephemeralPublicKey: Data?
    /// `x25519SignedRecipient` only: the sender's My Key, sealed so only the recipient reads it.
    public let sealedSender: Data?

    public init(
        algorithm: KDFAlgorithm = .pbkdf2SHA256,
        iterations: UInt32,
        salt: Data,
        ephemeralPublicKey: Data? = nil,
        sealedSender: Data? = nil
    ) {
        self.algorithm = algorithm
        self.iterations = iterations
        self.salt = salt
        self.ephemeralPublicKey = ephemeralPublicKey
        self.sealedSender = sealedSender
    }

    /// Fresh parameters with a random salt.
    public static func random(
        iterations: UInt32 = defaultIterations,
        algorithm: KDFAlgorithm = .pbkdf2SHA256
    ) -> KeyDerivationParameters {
        KeyDerivationParameters(algorithm: algorithm, iterations: iterations, salt: SecureRandom.bytes(count: saltLength))
    }

    func with(algorithm: KDFAlgorithm) -> KeyDerivationParameters {
        KeyDerivationParameters(
            algorithm: algorithm, iterations: iterations, salt: salt,
            ephemeralPublicKey: ephemeralPublicKey, sealedSender: sealedSender
        )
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
        case .x25519Recipient, .x25519SignedRecipient: throw EncryptionError.encryptedForAPerson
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
/// One one-off key pair is made per deriver (per batch). Each file still gets its own key,
/// because HKDF also takes the file's random salt. With a `sender` (the user's My Key) the file
/// also proves who sent it: see `IdentityKey.sender(of:)`.
public struct RecipientKeyDeriver: KeyDeriving {
    /// What `FileEncryptor` and `FileDecryptor` are given as the password: they require one,
    /// but these derivers ignore it.
    public static let placeholderPassword = "x25519"

    private let recipient: Curve25519.KeyAgreement.PublicKey
    private let sender: IdentityKey?
    private let ephemeralKey = Curve25519.KeyAgreement.PrivateKey()

    public init(recipient card: PublicKeyCard, sender: IdentityKey? = nil) throws {
        recipient = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: card.rawKey)
        self.sender = sender
    }

    public var algorithm: KDFAlgorithm { sender == nil ? .x25519Recipient : .x25519SignedRecipient }

    public func newParameters(iterations: UInt32) -> KeyDerivationParameters {
        let salt = SecureRandom.bytes(count: KeyDerivationParameters.saltLength)
        let ephemeral = ephemeralKey.publicKey.rawRepresentation
        let sealedSender = sender.flatMap { sender in
            try? RecipientKeyAgreement.sealSender(
                sender.publicCard.rawKey,
                shared: ephemeralKey.sharedSecretFromKeyAgreement(with: recipient),
                salt: salt, ephemeral: ephemeral, recipient: recipient.rawRepresentation
            )
        }
        return KeyDerivationParameters(
            algorithm: algorithm,
            iterations: 1,
            salt: salt,
            ephemeralPublicKey: ephemeral,
            sealedSender: sealedSender
        )
    }

    public func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        guard parameters.algorithm == algorithm,
              parameters.ephemeralPublicKey == ephemeralKey.publicKey.rawRepresentation,
              (sender == nil) == (parameters.sealedSender == nil) else {
            throw EncryptionError.keyDerivationFailed
        }
        let ephemeralShared = try ephemeralKey.sharedSecretFromKeyAgreement(with: recipient)
        guard let sender else {
            return try RecipientKeyAgreement.fileKey(
                shared: ephemeralShared, parameters: parameters, recipient: recipient.rawRepresentation
            )
        }
        return try RecipientKeyAgreement.signedFileKey(
            ephemeralShared: ephemeralShared,
            senderShared: sender.sharedSecret(with: recipient),
            parameters: parameters,
            recipient: recipient.rawRepresentation,
            sender: sender.publicCard.rawKey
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
        guard parameters.algorithm.isRecipient else {
            return try base.deriveKey(from: password, parameters: parameters)
        }
        let ephemeralShared = try identity.sharedSecret(with: RecipientKeyAgreement.ephemeralKey(in: parameters))
        let recipient = identity.publicCard.rawKey
        guard parameters.algorithm == .x25519SignedRecipient else {
            return try RecipientKeyAgreement.fileKey(shared: ephemeralShared, parameters: parameters, recipient: recipient)
        }
        // Not ours, or tampered with: the sender cannot be read, so the file is not for us.
        guard let sender = identity.senderKey(of: parameters) else { throw EncryptionError.notEncryptedForYou }
        return try RecipientKeyAgreement.signedFileKey(
            ephemeralShared: ephemeralShared,
            senderShared: identity.sharedSecret(with: sender),
            parameters: parameters,
            recipient: recipient,
            sender: sender.rawRepresentation
        )
    }
}

extension IdentityKey {
    /// Who sent a file or message encrypted for this identity, or `nil` if it carries no sender
    /// (older format) or is not for this identity.
    ///
    /// Only trust the answer once the file has opened: the sender's private key is part of the
    /// file key, so a file that decrypts was made by the holder of that key (or by this identity
    /// itself — the agreement is symmetric, which also means the recipient cannot prove it to
    /// anyone else).
    public func sender(of header: EncryptedFileHeader) -> PublicKeyCard? {
        senderKey(of: header.keyDerivation).map { PublicKeyCard(validatedKey: $0.rawRepresentation) }
    }

    func senderKey(of parameters: KeyDerivationParameters) -> Curve25519.KeyAgreement.PublicKey? {
        guard parameters.algorithm == .x25519SignedRecipient,
              let sealed = parameters.sealedSender,
              let ephemeral = try? RecipientKeyAgreement.ephemeralKey(in: parameters),
              let shared = try? sharedSecret(with: ephemeral),
              let raw = try? RecipientKeyAgreement.openSender(
                sealed, shared: shared, salt: parameters.salt,
                ephemeral: ephemeral.rawRepresentation, recipient: publicCard.rawKey
              ) else { return nil }
        return try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw)
    }
}

/// The HKDF both sides use: bound to the salt, the one-off key, the recipient key and, for
/// signed files, the sender key.
enum RecipientKeyAgreement {
    private static let info = Data("ProEncrypter recipient v1".utf8)
    private static let signedInfo = Data("ProEncrypter recipient v2 signed".utf8)
    private static let senderInfo = Data("ProEncrypter sender v1".utf8)
    /// Nonce, the 32-byte key and the tag of an AES-GCM box.
    static let sealedSenderLength = 12 + 32 + 16

    static func ephemeralKey(in parameters: KeyDerivationParameters) throws -> Curve25519.KeyAgreement.PublicKey {
        guard let raw = parameters.ephemeralPublicKey,
              let key = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw) else {
            throw EncryptionError.corruptedFile
        }
        return key
    }

    static func fileKey(shared: SharedSecret, parameters: KeyDerivationParameters, recipient: Data) throws -> SymmetricKey {
        guard let ephemeral = parameters.ephemeralPublicKey else { throw EncryptionError.corruptedFile }
        return shared.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: parameters.salt,
            sharedInfo: info + ephemeral + recipient,
            outputByteCount: 32
        )
    }

    /// Both agreements together (as in HPKE's Auth mode): only the sender or the recipient can
    /// compute the second, so a working key authenticates the sender to the recipient.
    static func signedFileKey(
        ephemeralShared: SharedSecret,
        senderShared: SharedSecret,
        parameters: KeyDerivationParameters,
        recipient: Data,
        sender: Data
    ) throws -> SymmetricKey {
        guard let ephemeral = parameters.ephemeralPublicKey else { throw EncryptionError.corruptedFile }
        let material = ephemeralShared.withUnsafeBytes { Data($0) } + senderShared.withUnsafeBytes { Data($0) }
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: material),
            salt: parameters.salt,
            info: signedInfo + ephemeral + recipient + sender,
            outputByteCount: 32
        )
    }

    /// The sender's public key is sealed with the one-off agreement, so the clear header does
    /// not say who sent the file to anyone but the recipient.
    static func sealSender(_ sender: Data, shared: SharedSecret, salt: Data, ephemeral: Data, recipient: Data) throws -> Data {
        let key = senderBoxKey(shared: shared, salt: salt, ephemeral: ephemeral, recipient: recipient)
        guard let combined = try AES.GCM.seal(sender, using: key).combined else { throw EncryptionError.keyDerivationFailed }
        return combined
    }

    static func openSender(_ sealed: Data, shared: SharedSecret, salt: Data, ephemeral: Data, recipient: Data) throws -> Data {
        let key = senderBoxKey(shared: shared, salt: salt, ephemeral: ephemeral, recipient: recipient)
        return try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
    }

    private static func senderBoxKey(shared: SharedSecret, salt: Data, ephemeral: Data, recipient: Data) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: salt, sharedInfo: senderInfo + ephemeral + recipient, outputByteCount: 32
        )
    }
}
