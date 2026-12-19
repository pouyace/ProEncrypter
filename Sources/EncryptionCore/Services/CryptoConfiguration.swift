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

/// Per-run choices made by the user when encrypting.
public struct EncryptionOptions: Equatable, Sendable {
    /// Give the output a random name so not even the file name leaks what it contains.
    /// The real name is still restored on decryption.
    public var hidesFileName: Bool
    /// After encrypting, re-read the result with the password and, only if it verifies,
    /// move the original to the Trash.
    public var removesOriginal: Bool
    /// Pad the content up to a size bucket so the encrypted file's length does not reveal the
    /// exact original size (at most ~12% larger, at least 1 KB).
    public var hidesFileSize: Bool
    /// The size every shorter content is padded up to. Text messages use less than files, so
    /// a disguised block stays short; their lengths are still hidden below it.
    var minimumPaddedLength = SizePadding.minimumLength

    public init(hidesFileName: Bool = false, removesOriginal: Bool = false, hidesFileSize: Bool = false) {
        self.hidesFileName = hidesFileName
        self.removesOriginal = removesOriginal
        self.hidesFileSize = hidesFileSize
    }
}

/// Receives a fraction in `0...1` while a file is processed. Called on a background thread.
public typealias ProgressHandler = @Sendable (Double) -> Void

/// Maps a 0…1 sub-task progress into `start…start+span` of an overall bar.
func scaled(_ progress: ProgressHandler?, from start: Double, span: Double) -> ProgressHandler? {
    guard let progress else { return nil }
    return { @Sendable value in progress(start + value * span) }
}
