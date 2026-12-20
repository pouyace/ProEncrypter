import Foundation

/// An encrypted file whose header and metadata have been read and authenticated,
/// positioned at the first data record. Plaintext is pulled one record at a time.
final class OpenedContainer {
    private static let maximumMetadataLength = 64 * 1024

    let metadata: FileMetadata
    let isPadded: Bool
    private let input: FileHandle
    private let cipher: RecordCipher
    private let maximumRecordLength: Int
    private var nextIndex: UInt64 = 1
    /// Content bytes returned so far (padding excluded).
    private(set) var processedByteCount: UInt64 = 0
    /// Every decrypted byte, padding included — checked against the metadata at the end.
    private var storedByteCount: UInt64 = 0
    private var isFinished = false

    convenience init(source: URL, password: String, keyDeriver: KeyDeriving) throws {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }
        try self.init(input: try FileHandle(forReadingFrom: source), password: password, keyDeriver: keyDeriver)
    }

    /// Reads strictly front to back, so `input` may be a pipe. Takes ownership: closed on
    /// failure here, or by `close()`.
    init(input: FileHandle, password: String, keyDeriver: KeyDeriving) throws {
        guard !password.isEmpty else {
            try? input.close()
            throw EncryptionError.emptyPassword
        }
        do {
            let header = try EncryptedFileHeader.read(from: input)
            let key = try keyDeriver.deriveKey(from: password, parameters: header.keyDerivation)
            let cipher = RecordCipher(key: key, header: header)

            guard let record = try RecordIO.read(from: input, maximumLength: Self.maximumMetadataLength),
                  record.kind == .metadata else {
                throw EncryptionError.corruptedFile
            }
            let metadataBytes: Data
            do {
                metadataBytes = try cipher.open(record.sealed, kind: .metadata, index: 0)
            } catch EncryptionError.wrongPassword where header.isForRecipient {
                // No password was involved: the file was encrypted for someone else's key.
                throw EncryptionError.notEncryptedForYou
            }
            let metadata = try FileMetadata.decode(from: metadataBytes)
            // The (authenticated) header version and the metadata must agree about padding.
            let isPadded = metadata.paddingByteCount != nil
            guard header.permitsPadding(isPadded), metadata.storedByteCount != nil else {
                throw EncryptionError.corruptedFile
            }
            self.metadata = metadata
            self.isPadded = isPadded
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

    /// The next authenticated chunk of plaintext, or `nil` once the final record has been read.
    ///
    /// The final chunk is only returned after checking that nothing follows it and that the total
    /// size matches the metadata, so a consumer never mistakes a truncated file for a complete one.
    func nextPlaintext() throws -> Data? {
        guard !isFinished else { return nil }
        guard let record = try RecordIO.read(from: input, maximumLength: maximumRecordLength),
              record.kind != .metadata else {
            // Reached EOF before the final record: the file was truncated.
            throw EncryptionError.corruptedFile
        }
        let decrypted = try cipher.open(record.sealed, kind: record.kind, index: nextIndex)
        storedByteCount += UInt64(decrypted.count)
        nextIndex += 1
        // Padding follows the content, so only the part before `originalByteCount` is handed out.
        let remainingContent = metadata.originalByteCount - processedByteCount
        let plaintext = UInt64(decrypted.count) <= remainingContent
            ? decrypted
            : Data(decrypted.prefix(Int(remainingContent)))
        processedByteCount += UInt64(plaintext.count)

        if record.kind == .finalData {
            guard try input.readExactly(1).isEmpty, storedByteCount == metadata.storedByteCount else {
                throw EncryptionError.corruptedFile
            }
            isFinished = true
        }
        return plaintext
    }

    /// Pushes every remaining chunk of plaintext to `sink`, in order.
    func streamPlaintext(progress: ProgressHandler?, sink: (Data) throws -> Void) throws {
        let expectedBytes = metadata.originalByteCount
        progress?(0)
        while true {
            try Task.checkCancellation()
            guard let plaintext = try nextPlaintext() else { return }
            try sink(plaintext)
            progress?(expectedBytes == 0 ? 1 : min(1, Double(processedByteCount) / Double(expectedBytes)))
        }
    }
}

/// Exposes a container's plaintext as a `ByteSource`, so it can be fed straight into
/// `FileEncryptor` — re-encryption without the plaintext ever touching the disk.
final class DecryptingByteSource: ByteSource {
    private let container: OpenedContainer
    private var buffer = Data()

    init(container: OpenedContainer) {
        self.container = container
    }

    var totalByteCount: UInt64 { container.metadata.originalByteCount }
    var originalFileName: String { container.metadata.originalFileName }
    var isPadded: Bool { container.isPadded }

    func read(upTo count: Int) throws -> Data {
        while buffer.isEmpty {
            guard let next = try container.nextPlaintext() else { return Data() }
            buffer = next
        }
        let piece = Data(buffer.prefix(count))
        buffer.removeFirst(piece.count)
        return piece
    }

    func close() {
        container.close()
    }
}
