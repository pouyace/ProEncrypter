import Foundation

/// Restores the original file from a `.pxenc` container.
public struct FileDecryptor: Sendable {
    private static let maximumMetadataLength = 64 * 1024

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
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }

        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }

        let header = try EncryptedFileHeader(parsing: try input.readExactly(EncryptedFileHeader.serializedLength))
        let key = try keyDeriver.deriveKey(from: password, parameters: header.keyDerivation)
        let cipher = RecordCipher(key: key, header: header)

        let metadata = try readMetadata(from: input, cipher: cipher)
        let fileName = try metadata.sanitizedFileName()

        return try AtomicFileWriter.write(toDirectory: directory, preferredName: fileName) { output in
            try streamChunks(
                from: input,
                to: output,
                cipher: cipher,
                maximumRecordLength: Int(header.chunkSize) + RecordCipher.tagLength,
                expectedBytes: metadata.originalByteCount,
                progress: progress
            )
        }
    }

    private func readMetadata(from input: FileHandle, cipher: RecordCipher) throws -> FileMetadata {
        guard let record = try RecordIO.read(from: input, maximumLength: Self.maximumMetadataLength),
              record.kind == .metadata else {
            throw EncryptionError.corruptedFile
        }
        return try FileMetadata.decode(from: try cipher.open(record.sealed, kind: .metadata, index: 0))
    }

    private func streamChunks(
        from input: FileHandle,
        to output: FileHandle,
        cipher: RecordCipher,
        maximumRecordLength: Int,
        expectedBytes: UInt64,
        progress: ProgressHandler?
    ) throws {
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
            try output.write(contentsOf: plaintext)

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
