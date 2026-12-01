import Foundation

/// Tunables shared by the encryptor and decryptor.
public struct CryptoConfiguration: Sendable {
    public static let standard = CryptoConfiguration()

    /// Size of each independently authenticated plaintext chunk.
    public var chunkSize: Int
    /// PBKDF2 iteration count used for new files.
    public var iterations: UInt32
    /// Extension appended to encrypted files.
    public var fileExtension: String

    public init(
        chunkSize: Int = 1 << 20,
        iterations: UInt32 = KeyDerivationParameters.defaultIterations,
        fileExtension: String = "pxenc"
    ) {
        precondition(chunkSize > 0 && chunkSize <= Int(EncryptedFileHeader.maximumChunkSize))
        self.chunkSize = chunkSize
        self.iterations = iterations
        self.fileExtension = fileExtension
    }
}

/// Receives a fraction in `0...1` while a file is processed. Called on a background thread.
public typealias ProgressHandler = @Sendable (Double) -> Void
