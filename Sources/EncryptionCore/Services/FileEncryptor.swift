import Foundation

/// Encrypts any file (image, movie, text, …) — or several files bundled together — into an
/// opaque `.pxenc` container.
///
/// Input is streamed chunk by chunk, so memory use stays flat even for very large movies,
/// and bundles are assembled on the fly without an unencrypted temporary file.
public struct FileEncryptor: Sendable {
    private let configuration: CryptoConfiguration
    /// Internal so a re-encryption can verify its output with the same deriver.
    let keyDeriver: KeyDeriving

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
        return try encrypt(
            source: try FileByteSource(url: source),
            originalName: source.lastPathComponent,
            into: directory, password: password, options: options, progress: progress
        )
    }

    /// Encrypts bytes that have no file of their own (e.g. read from a pipe), stored as `name`.
    ///
    /// The container records the exact size before the data, so the bytes must be complete up
    /// front. `name` must be a plain file name, and not one that would decrypt as an archive.
    @discardableResult
    public func encrypt(
        data: Data,
        named name: String,
        into directory: URL,
        password: String,
        options: EncryptionOptions = EncryptionOptions(),
        progress: ProgressHandler? = nil
    ) throws -> URL {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }
        let originalName = try FileNameSanitizer.sanitize(name)
        guard originalName == name, !BundleArchive.isBundleName(originalName) else { throw EncryptionError.invalidFileName }
        return try encrypt(
            source: DataByteSource(data),
            originalName: originalName,
            into: directory, password: password, options: options, progress: progress
        )
    }

    /// Packs `files` into a single encrypted archive named `<name>.pxbundle.pxenc`.
    /// Decrypting it recreates a folder called `name` containing every file.
    @discardableResult
    public func encryptBundle(
        files: [URL],
        named name: String,
        into directory: URL,
        password: String,
        options: EncryptionOptions = EncryptionOptions(),
        progress: ProgressHandler? = nil
    ) throws -> URL {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }
        return try encrypt(
            source: try BundleByteSource(files: files),
            originalName: "\(try FileNameSanitizer.sanitize(name)).\(BundleArchive.fileExtension)",
            into: directory, password: password, options: options, progress: progress
        )
    }

    // MARK: - Shared pipeline

    /// Encrypts any byte stream. `outputName` overrides the name derived from `originalName`.
    func encrypt(
        source: ByteSource,
        originalName: String,
        outputName preferredOutputName: String? = nil,
        into directory: URL,
        password: String,
        options: EncryptionOptions,
        progress: ProgressHandler?
    ) throws -> URL {
        defer { source.close() }

        let content: ByteSource = options.hidesFileSize ? PaddedByteSource(padding: source, minimumLength: options.minimumPaddedLength) : source
        let header = EncryptedFileHeader.makeNew(
            iterations: configuration.iterations,
            chunkSize: UInt32(configuration.chunkSize),
            padded: options.hidesFileSize,
            algorithm: keyDeriver.algorithm
        )
        let key = try keyDeriver.deriveKey(from: password, parameters: header.keyDerivation)
        let cipher = RecordCipher(key: key, header: header)
        let metadata = FileMetadata(
            originalFileName: originalName,
            originalByteCount: source.totalByteCount,
            paddingByteCount: options.hidesFileSize ? content.totalByteCount - source.totalByteCount : nil
        )

        let outputName = preferredOutputName ?? outputFileName(forOriginalName: originalName, options: options)
        return try AtomicFileWriter.write(toDirectory: directory, preferredName: outputName) { output in
            try output.write(contentsOf: header.serialized())
            try RecordIO.write(
                try cipher.seal(try metadata.encoded(), kind: .metadata, index: 0),
                kind: .metadata,
                to: output
            )
            try streamChunks(from: content, to: output, cipher: cipher, progress: progress)
        }
    }

    private func outputFileName(forOriginalName originalName: String, options: EncryptionOptions) -> String {
        let baseName = options.hidesFileName
            ? SecureRandom.bytes(count: 8).map { String(format: "%02x", $0) }.joined()
            : originalName
        return "\(baseName).\(configuration.fileExtension)"
    }

    private func streamChunks(
        from source: ByteSource,
        to output: FileHandle,
        cipher: RecordCipher,
        progress: ProgressHandler?
    ) throws {
        let chunkSize = configuration.chunkSize
        let totalBytes = source.totalByteCount
        var index: UInt64 = 1
        var processed: UInt64 = 0
        var current = try source.readChunk(chunkSize)

        progress?(0)
        while true {
            try Task.checkCancellation()
            // Look ahead one chunk so the last one can be marked final.
            let next = current.count == chunkSize ? try source.readChunk(chunkSize) : Data()
            let kind: RecordKind = next.isEmpty ? .finalData : .data

            try RecordIO.write(try cipher.seal(current, kind: kind, index: index), kind: kind, to: output)

            processed += UInt64(current.count)
            progress?(totalBytes == 0 ? 1 : min(1, Double(processed) / Double(totalBytes)))

            if kind == .finalData { break }
            current = next
            index += 1
        }
    }
}
