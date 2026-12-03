import Foundation

/// An encrypted file whose header and metadata have been read and authenticated,
/// positioned at the first data record. Plaintext is pulled one record at a time.
final class OpenedContainer {
    private static let maximumMetadataLength = 64 * 1024

    let metadata: FileMetadata
    private let input: FileHandle
    private let cipher: RecordCipher
    private let maximumRecordLength: Int
    private var nextIndex: UInt64 = 1
    private(set) var processedByteCount: UInt64 = 0
    private var isFinished = false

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
        let plaintext = try cipher.open(record.sealed, kind: record.kind, index: nextIndex)
        processedByteCount += UInt64(plaintext.count)
        nextIndex += 1

        if record.kind == .finalData {
            guard try input.readExactly(1).isEmpty, processedByteCount == metadata.originalByteCount else {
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
