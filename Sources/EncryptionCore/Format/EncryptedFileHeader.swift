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
/// ```
public struct EncryptedFileHeader: Equatable, Sendable {
    public static let magic = Data("PXENC".utf8)
    public static let currentVersion: UInt8 = 1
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
    static func makeNew(iterations: UInt32, chunkSize: UInt32) -> EncryptedFileHeader {
        EncryptedFileHeader(
            keyDerivation: .random(iterations: iterations),
            noncePrefix: SecureRandom.bytes(count: noncePrefixLength),
            chunkSize: chunkSize
        )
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
        return writer.data
    }

    public init(parsing data: Data) throws {
        var reader = BinaryReader(data)
        guard data.count >= Self.magic.count,
              try reader.readBytes(Self.magic.count) == Self.magic else {
            throw EncryptionError.notAnEncryptedFile
        }
        let version = try reader.read(UInt8.self)
        guard version == Self.currentVersion else { throw EncryptionError.unsupportedVersion(version) }

        guard let algorithm = KDFAlgorithm(rawValue: try reader.read(UInt8.self)) else {
            throw EncryptionError.corruptedFile
        }
        let iterations = try reader.read(UInt32.self)
        let salt = try reader.readBytes(KeyDerivationParameters.saltLength)
        let noncePrefix = try reader.readBytes(Self.noncePrefixLength)
        let chunkSize = try reader.read(UInt32.self)

        guard (1...KeyDerivationParameters.maximumIterations).contains(iterations),
              (1...Self.maximumChunkSize).contains(chunkSize) else {
            throw EncryptionError.corruptedFile
        }

        self.init(
            version: version,
            keyDerivation: KeyDerivationParameters(algorithm: algorithm, iterations: iterations, salt: salt),
            noncePrefix: noncePrefix,
            chunkSize: chunkSize
        )
    }
}
