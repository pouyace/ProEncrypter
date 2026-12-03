import Foundation

/// What a successful verification learned about an encrypted file.
public struct VerifiedFileInfo: Equatable, Sendable {
    public let originalFileName: String
    public let originalByteCount: UInt64

    public init(originalFileName: String, originalByteCount: UInt64) {
        self.originalFileName = originalFileName
        self.originalByteCount = originalByteCount
    }
}

/// A decrypted file held only in memory.
public struct DecryptedContent: Sendable {
    public let fileName: String
    public let data: Data

    public init(fileName: String, data: Data) {
        self.fileName = fileName
        self.data = data
    }
}

/// Restores (or just verifies) the original file from a `.pxenc` container.
public struct FileDecryptor: Sendable {
    /// Largest file `decryptInMemory` will load.
    public static let defaultPreviewLimit: UInt64 = 64 << 20

    private let keyDeriver: KeyDeriving

    public init(keyDeriver: KeyDeriving = PBKDF2KeyDeriver()) {
        self.keyDeriver = keyDeriver
    }

    /// Decrypts `source` into `directory`, restoring the original file name.
    /// - Returns: URL of the restored file.
    @discardableResult
    public func decrypt(
        fileAt source: URL,
        into directory: URL,
        password: String,
        progress: ProgressHandler? = nil
    ) throws -> URL {
        let container = try OpenedContainer(source: source, password: password, keyDeriver: keyDeriver)
        defer { container.close() }

        let fileName = try container.metadata.sanitizedFileName()
        if BundleArchive.isBundleName(fileName) {
            // Archives become a folder of files, extracted while decrypting.
            let folderName = (fileName as NSString).deletingPathExtension
            return try AtomicDirectoryWriter.write(toDirectory: directory, preferredName: folderName) { folder in
                let extractor = BundleExtractor(directory: folder)
                try container.streamPlaintext(progress: progress) { try extractor.consume($0) }
                try extractor.finish()
            }
        }
        return try AtomicFileWriter.write(toDirectory: directory, preferredName: fileName) { output in
            try container.streamPlaintext(progress: progress) { try output.write(contentsOf: $0) }
        }
    }

    /// Checks that `password` is correct and every byte of `source` is intact, without writing anything.
    @discardableResult
    public func verify(
        fileAt source: URL,
        password: String,
        progress: ProgressHandler? = nil
    ) throws -> VerifiedFileInfo {
        let container = try OpenedContainer(source: source, password: password, keyDeriver: keyDeriver)
        defer { container.close() }

        try container.streamPlaintext(progress: progress) { _ in }
        return VerifiedFileInfo(
            originalFileName: container.metadata.originalFileName,
            originalByteCount: container.metadata.originalByteCount
        )
    }

    /// Decrypts `source` into memory for previewing; nothing is written to disk.
    /// The size limit is checked against the authenticated metadata *before* any data is read.
    public func decryptInMemory(
        fileAt source: URL,
        password: String,
        maximumByteCount: UInt64 = defaultPreviewLimit
    ) throws -> DecryptedContent {
        let container = try OpenedContainer(source: source, password: password, keyDeriver: keyDeriver)
        defer { container.close() }

        let byteCount = container.metadata.originalByteCount
        guard byteCount <= maximumByteCount else {
            throw EncryptionError.tooLargeForPreview(limit: maximumByteCount)
        }
        var data = Data()
        data.reserveCapacity(Int(byteCount))
        try container.streamPlaintext(progress: nil) { data.append($0) }
        return DecryptedContent(fileName: try container.metadata.sanitizedFileName(), data: data)
    }

    /// Opens `source` as a stream of authenticated plaintext, e.g. to re-encrypt it.
    func plaintextSource(fileAt source: URL, password: String) throws -> DecryptingByteSource {
        DecryptingByteSource(
            container: try OpenedContainer(source: source, password: password, keyDeriver: keyDeriver)
        )
    }
}
