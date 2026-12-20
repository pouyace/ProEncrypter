import Foundation

/// Fixed-size, unencrypted preamble of every `.pxenc` file.
///
/// ```
/// offset size  field
///  0      5    magic "PXENC"
///  5      1    format version
///  6      1    KDF algorithm
///  7      4    KDF iterations (UInt32, big-endian)
/// 11     16    KDF salt
/// 27      4    nonce prefix
/// 31      4    plaintext chunk size (UInt32, big-endian)
/// 35     32    v4, v5: a one-off X25519 public key
/// 67     60    v5 only: the sender's My Key, sealed (AES-GCM) for the recipient
/// ```
public struct EncryptedFileHeader: Equatable, Sendable {
    public static let magic = Data("PXENC".utf8)
    public static let currentVersion: UInt8 = 1
    /// Same layout as v1; the plaintext stream ends with padding recorded in the metadata.
    /// A separate version makes older apps report "unsupported" instead of "damaged".
    public static let paddedVersion: UInt8 = 2
    /// Same layout again; the key needs a keyfile too, and padding is optional (see the metadata).
    /// Older apps report "unsupported" instead of "wrong password".
    public static let keyfileVersion: UInt8 = 3
    /// Encrypted for a person: no password, the key comes from X25519 (see `RecipientKeyDeriver`).
    /// The header grows by the sender's public key; padding is optional, as in v3.
    public static let recipientVersion: UInt8 = 4
    /// As v4, plus the sealed sender key: the file proves who sent it (`IdentityKey.sender(of:)`).
    public static let signedRecipientVersion: UInt8 = 5
    public static let supportedVersions: ClosedRange<UInt8> = 1...5
    public static let ephemeralKeyLength = 32
    public static let sealedSenderLength = RecipientKeyAgreement.sealedSenderLength
    public static let noncePrefixLength = 4
    public static let maximumChunkSize: UInt32 = 64 << 20
    public static let serializedLength =
        magic.count + 1 + 1 + 4 + KeyDerivationParameters.saltLength + noncePrefixLength + 4

    public let version: UInt8
    public let keyDerivation: KeyDerivationParameters
    public let noncePrefix: Data
    public let chunkSize: UInt32

    public init(
        version: UInt8 = currentVersion,
        keyDerivation: KeyDerivationParameters,
        noncePrefix: Data,
        chunkSize: UInt32
    ) {
        self.version = version
        self.keyDerivation = keyDerivation
        self.noncePrefix = noncePrefix
        self.chunkSize = chunkSize
    }

    /// A header for a brand-new file with random salt and nonce prefix.
    static func makeNew(
        iterations: UInt32,
        chunkSize: UInt32,
        padded: Bool = false,
        algorithm: KDFAlgorithm = .pbkdf2SHA256
    ) -> EncryptedFileHeader {
        makeNew(parameters: .random(iterations: iterations, algorithm: algorithm), chunkSize: chunkSize, padded: padded)
    }

    /// A header for new `parameters` (from `KeyDeriving.newParameters`).
    static func makeNew(parameters: KeyDerivationParameters, chunkSize: UInt32, padded: Bool) -> EncryptedFileHeader {
        let version: UInt8
        switch parameters.algorithm {
        case .pbkdf2SHA256Keyfile: version = keyfileVersion
        case .x25519Recipient: version = recipientVersion
        case .x25519SignedRecipient: version = signedRecipientVersion
        case .pbkdf2SHA256: version = padded ? paddedVersion : currentVersion
        }
        return EncryptedFileHeader(
            version: version,
            keyDerivation: parameters,
            noncePrefix: SecureRandom.bytes(count: noncePrefixLength),
            chunkSize: chunkSize
        )
    }

    /// Opening the file needs a keyfile as well as the password.
    public var requiresKeyfile: Bool { keyDerivation.algorithm == .pbkdf2SHA256Keyfile }

    /// Encrypted for a person: opens with their private key, not with a password.
    public var isForRecipient: Bool { keyDerivation.algorithm.isRecipient }

    /// Bytes in the serialized header (v4 adds the one-off key, v5 the sealed sender too).
    public var length: Int { Self.serializedLength + Self.extraLength(forVersion: version) }

    /// Bytes after the fixed part, by version.
    static func extraLength(forVersion version: UInt8) -> Int {
        switch version {
        case recipientVersion: return ephemeralKeyLength
        case signedRecipientVersion: return ephemeralKeyLength + sealedSenderLength
        default: return 0
        }
    }

    /// Reads a whole header from `handle`, front to back (so pipes work).
    static func read(from handle: FileHandle) throws -> EncryptedFileHeader {
        var bytes = try handle.readExactly(serializedLength)
        if bytes.count == serializedLength {
            let extra = extraLength(forVersion: bytes[bytes.startIndex + magic.count])
            if extra > 0 { bytes += try handle.readExactly(extra) }
        }
        return try EncryptedFileHeader(parsing: bytes)
    }

    /// What the clear header alone says about size padding: never for v1, always for v2; `nil`
    /// for v3, which records it in the encrypted metadata (known only with the password).
    public var paddingFromHeader: Bool? {
        switch version {
        case Self.currentVersion: return false
        case Self.paddedVersion: return true
        default: return nil
        }
    }

    /// Whether the (authenticated) metadata may say the content is or is not padded:
    /// v1 never is, v2 always is, v3 records it in the metadata either way.
    func permitsPadding(_ isPadded: Bool) -> Bool {
        switch version {
        case Self.currentVersion: return !isPadded
        case Self.paddedVersion: return isPadded
        default: return true
        }
    }

    public func serialized() -> Data {
        var writer = BinaryWriter()
        writer.write(Self.magic)
        writer.write(version)
        writer.write(keyDerivation.algorithm.rawValue)
        writer.write(keyDerivation.iterations)
        writer.write(keyDerivation.salt)
        writer.write(noncePrefix)
        writer.write(chunkSize)
        if let ephemeral = keyDerivation.ephemeralPublicKey { writer.write(ephemeral) }
        if let sealedSender = keyDerivation.sealedSender { writer.write(sealedSender) }
        return writer.data
    }

    public init(parsing data: Data) throws {
        var reader = BinaryReader(data)
        guard data.count >= Self.magic.count,
              try reader.readBytes(Self.magic.count) == Self.magic else {
            throw EncryptionError.notAnEncryptedFile
        }
        let version = try reader.read(UInt8.self)
        guard Self.supportedVersions.contains(version) else { throw EncryptionError.unsupportedVersion(version) }

        guard let algorithm = KDFAlgorithm(rawValue: try reader.read(UInt8.self)) else {
            throw EncryptionError.corruptedFile
        }
        let iterations = try reader.read(UInt32.self)
        let salt = try reader.readBytes(KeyDerivationParameters.saltLength)
        let noncePrefix = try reader.readBytes(Self.noncePrefixLength)
        let chunkSize = try reader.read(UInt32.self)

        guard (1...KeyDerivationParameters.maximumIterations).contains(iterations),
              (1...Self.maximumChunkSize).contains(chunkSize),
              (version == Self.keyfileVersion) == (algorithm == .pbkdf2SHA256Keyfile),
              (version == Self.recipientVersion) == (algorithm == .x25519Recipient),
              (version == Self.signedRecipientVersion) == (algorithm == .x25519SignedRecipient) else {
            throw EncryptionError.corruptedFile
        }
        let ephemeral = algorithm.isRecipient ? try reader.readBytes(Self.ephemeralKeyLength) : nil
        let sealedSender = version == Self.signedRecipientVersion ? try reader.readBytes(Self.sealedSenderLength) : nil

        self.init(
            version: version,
            keyDerivation: KeyDerivationParameters(
                algorithm: algorithm, iterations: iterations, salt: salt,
                ephemeralPublicKey: ephemeral, sealedSender: sealedSender
            ),
            noncePrefix: noncePrefix,
            chunkSize: chunkSize
        )
    }
}
