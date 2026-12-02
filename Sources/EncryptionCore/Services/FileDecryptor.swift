import Foundation

/// What a successful verification learned about an encrypted file.
public struct VerifiedFileInfo: Equatable, Sendable {
    public let originalFileName: String
    public let originalByteCount: UInt64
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
}

// MARK: - Reading a container

/// An encrypted file whose header and metadata have been read and authenticated,
/// positioned at the first data record.
private struct OpenedContainer {
    private static let maximumMetadataLength = 64 * 1024

    let metadata: FileMetadata
    private let input: FileHandle
    private let cipher: RecordCipher
    private let maximumRecordLength: Int

    init(source: URL, password: String, keyDeriver: KeyDeriving) throws {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }

        let input = try FileHandle(forReadingFrom: source)
        do {
            let header = try EncryptedFileHeader(parsing: try input.readExactly(EncryptedFileHeader.serializedLength))
            let key = try keyDeriver.deriveKey(from: password, parameters: header.keyDerivation)
            let cipher = RecordCipher(key: key, header: header)

            guard let record = try RecordIO.read(from: input, maximumLength: Self.maximumMetadataLength),
                  record.kind == .metadata else {
                throw EncryptionError.corruptedFile
            }
            self.metadata = try FileMetadata.decode(from: try cipher.open(record.sealed, kind: .metadata, index: 0))
            self.input = input
            self.cipher = cipher
            self.maximumRecordLength = Int(header.chunkSize) + RecordCipher.tagLength
        } catch {
            try? input.close()
            throw error
        }
    }

    func close() {
        try? input.close()
    }

    /// Authenticates and decrypts every data record in order, handing plaintext to `sink`.
    func streamPlaintext(progress: ProgressHandler?, sink: (Data) throws -> Void) throws {
        let expectedBytes = metadata.originalByteCount
        var index: UInt64 = 1
        var processed: UInt64 = 0

        progress?(0)
        while true {
            try Task.checkCancellation()
            guard let record = try RecordIO.read(from: input, maximumLength: maximumRecordLength),
                  record.kind != .metadata else {
                // Reached EOF before the final record: the file was truncated.
                throw EncryptionError.corruptedFile
            }
            let plaintext = try cipher.open(record.sealed, kind: record.kind, index: index)
            try sink(plaintext)

            processed += UInt64(plaintext.count)
            progress?(expectedBytes == 0 ? 1 : min(1, Double(processed) / Double(expectedBytes)))

            if record.kind == .finalData { break }
            index += 1
        }

        // Nothing may follow the final record, and the size must match.
        guard try input.readExactly(1).isEmpty, processed == expectedBytes else {
            throw EncryptionError.corruptedFile
        }
    }
}
