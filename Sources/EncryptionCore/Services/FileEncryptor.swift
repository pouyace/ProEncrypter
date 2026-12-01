import Foundation

/// Encrypts any file (image, movie, text, …) into an opaque `.pxenc` container.
///
/// Files are streamed chunk by chunk, so memory use stays flat even for very large movies.
public struct FileEncryptor: Sendable {
    private let configuration: CryptoConfiguration
    private let keyDeriver: KeyDeriving

    public init(configuration: CryptoConfiguration = .standard, keyDeriver: KeyDeriving = PBKDF2KeyDeriver()) {
        self.configuration = configuration
        self.keyDeriver = keyDeriver
    }

    /// Encrypts `source` and writes the result into `directory`.
    /// - Returns: URL of the newly created encrypted file.
    @discardableResult
    public func encrypt(
        fileAt source: URL,
        into directory: URL,
        password: String,
        options: EncryptionOptions = EncryptionOptions(),
        progress: ProgressHandler? = nil
    ) throws -> URL {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }

        let header = EncryptedFileHeader.makeNew(
            iterations: configuration.iterations,
            chunkSize: UInt32(configuration.chunkSize)
        )
        let key = try keyDeriver.deriveKey(from: password, parameters: header.keyDerivation)
        let cipher = RecordCipher(key: key, header: header)

        let totalBytes = try Self.fileSize(of: source)
        let metadata = FileMetadata(originalFileName: source.lastPathComponent, originalByteCount: totalBytes)
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }

        let outputName = outputFileName(for: source, options: options)
        return try AtomicFileWriter.write(toDirectory: directory, preferredName: outputName) { output in
            try output.write(contentsOf: header.serialized())
            try RecordIO.write(
                try cipher.seal(try metadata.encoded(), kind: .metadata, index: 0),
                kind: .metadata,
                to: output
            )
            try streamChunks(from: input, to: output, cipher: cipher, totalBytes: totalBytes, progress: progress)
        }
    }

    private func outputFileName(for source: URL, options: EncryptionOptions) -> String {
        let baseName = options.hidesFileName
            ? SecureRandom.bytes(count: 8).map { String(format: "%02x", $0) }.joined()
            : source.lastPathComponent
        return "\(baseName).\(configuration.fileExtension)"
    }

    private func streamChunks(
        from input: FileHandle,
        to output: FileHandle,
        cipher: RecordCipher,
        totalBytes: UInt64,
        progress: ProgressHandler?
    ) throws {
        let chunkSize = configuration.chunkSize
        var index: UInt64 = 1
        var processed: UInt64 = 0
        var current = try input.readExactly(chunkSize)

        progress?(0)
        while true {
            try Task.checkCancellation()
            // Look ahead one chunk so the last one can be marked final.
            let next = current.count == chunkSize ? try input.readExactly(chunkSize) : Data()
            let kind: RecordKind = next.isEmpty ? .finalData : .data

            try RecordIO.write(try cipher.seal(current, kind: kind, index: index), kind: kind, to: output)

            processed += UInt64(current.count)
            progress?(totalBytes == 0 ? 1 : min(1, Double(processed) / Double(totalBytes)))

            if kind == .finalData { break }
            current = next
            index += 1
        }
    }

    static func fileSize(of url: URL) throws -> UInt64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.uint64Value ?? 0
    }
}
