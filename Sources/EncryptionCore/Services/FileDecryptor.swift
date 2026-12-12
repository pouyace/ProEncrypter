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

/// What a preview shows: a single file's bytes, or an archive's list of files.
public enum PreviewContent: Sendable {
    case file(DecryptedContent)
    /// `name` is the folder the archive restores to; listing has no size limit.
    case archive(name: String, entries: [ArchiveEntry])
}

/// Where encrypted bytes come from. A handle (e.g. a pipe) is read front to back exactly once
/// and closed afterwards, so nothing that needs a second pass can take one.
public enum EncryptedSource {
    case file(URL)
    case handle(FileHandle)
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
    ///
    /// An archive becomes a folder. `selection` (archives only) restores just those entries, or
    /// everything under those folders; the rest is still read, so tampering is still detected.
    /// - Returns: URL of the restored file or folder.
    @discardableResult
    public func decrypt(
        fileAt source: URL,
        into directory: URL,
        password: String,
        selection: Set<String>? = nil,
        progress: ProgressHandler? = nil
    ) throws -> URL {
        try decrypt(.file(source), into: directory, password: password, selection: selection, progress: progress)
    }

    /// `decrypt(fileAt:…)` for any source, e.g. a pipe.
    @discardableResult
    public func decrypt(
        _ source: EncryptedSource,
        into directory: URL,
        password: String,
        selection: Set<String>? = nil,
        progress: ProgressHandler? = nil
    ) throws -> URL {
        let container = try open(source, password: password)
        defer { container.close() }

        let fileName = try container.metadata.sanitizedFileName()
        if BundleArchive.isBundleName(fileName) {
            // Archives become a folder of files, extracted while decrypting.
            let folderName = (fileName as NSString).deletingPathExtension
            return try AtomicDirectoryWriter.write(toDirectory: directory, preferredName: folderName) { folder in
                let extractor = BundleExtractor(directory: folder, selection: selection)
                let parser = BundleParser(sink: extractor)
                try container.streamPlaintext(progress: progress) { try parser.consume($0) }
                try parser.finish()
                // Nothing written means a typo in the selection; leave no empty folder behind.
                if selection != nil, extractor.extractedCount == 0 { throw EncryptionError.noMatchingEntries }
            }
        }
        guard selection == nil else { throw EncryptionError.notAnArchive }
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
        try verify(.file(source), password: password, progress: progress)
    }

    /// `verify(fileAt:…)` for any source, e.g. a pipe.
    @discardableResult
    public func verify(_ source: EncryptedSource, password: String, progress: ProgressHandler? = nil) throws -> VerifiedFileInfo {
        let container = try open(source, password: password)
        defer { container.close() }

        try container.streamPlaintext(progress: progress) { _ in }
        return VerifiedFileInfo(
            originalFileName: container.metadata.originalFileName,
            originalByteCount: container.metadata.originalByteCount
        )
    }

    /// Lists an archive's files without writing anything. The whole archive is still decrypted
    /// and authenticated, so a listing of a damaged archive fails rather than lying.
    public func listArchive(fileAt source: URL, password: String, progress: ProgressHandler? = nil) throws -> [ArchiveEntry] {
        try listArchive(.file(source), password: password, progress: progress)
    }

    /// `listArchive(fileAt:…)` for any source, e.g. a pipe.
    public func listArchive(_ source: EncryptedSource, password: String, progress: ProgressHandler? = nil) throws -> [ArchiveEntry] {
        let container = try open(source, password: password)
        defer { container.close() }
        guard BundleArchive.isBundleName(try container.metadata.sanitizedFileName()) else {
            throw EncryptionError.notAnArchive
        }
        let lister = BundleLister()
        let parser = BundleParser(sink: lister)
        try container.streamPlaintext(progress: progress) { try parser.consume($0) }
        try parser.finish()
        return lister.entries
    }

    /// Opens `source` once for a preview: an archive is listed (any size), a single file is
    /// decrypted into memory within `maximumByteCount`. Nothing is written to disk either way.
    public func openForPreview(
        fileAt source: URL,
        password: String,
        maximumByteCount: UInt64 = defaultPreviewLimit
    ) throws -> PreviewContent {
        let container = try open(.file(source), password: password)
        defer { container.close() }
        let fileName = try container.metadata.sanitizedFileName()
        guard BundleArchive.isBundleName(fileName) else {
            return .file(try Self.readIntoMemory(container, maximumByteCount: maximumByteCount))
        }
        let lister = BundleLister()
        let parser = BundleParser(sink: lister)
        try container.streamPlaintext(progress: nil) { try parser.consume($0) }
        try parser.finish()
        return .archive(name: (fileName as NSString).deletingPathExtension, entries: lister.entries)
    }

    /// Decrypts one file inside the archive `source` into memory, by its exact path from
    /// `listArchive`. The whole archive is still read and authenticated; nothing is written.
    public func openEntryForPreview(
        fileAt source: URL,
        password: String,
        entryPath: String,
        maximumByteCount: UInt64 = defaultPreviewLimit
    ) throws -> DecryptedContent {
        var data = Data()
        let entry = try readPlaintext(
            of: try open(.file(source), password: password),
            entryPath: entryPath, maximumByteCount: maximumByteCount, progress: nil
        ) { data.append($0) }
        return DecryptedContent(fileName: (entry as NSString).lastPathComponent, data: data)
    }

    /// Hands the plaintext of `source` to `output` record by record, e.g. to write it to a pipe.
    ///
    /// For an archive, `entryPath` names the one file to stream. Each chunk is authenticated
    /// before it is handed on, but a file cut short is only detected at the end: when this
    /// throws, the consumer has seen a prefix and must treat the output as invalid.
    /// - Returns: The original file name, or the entry's path inside the archive.
    @discardableResult
    public func streamPlaintext(
        fileAt source: URL,
        password: String,
        entryPath: String? = nil,
        progress: ProgressHandler? = nil,
        to output: (Data) throws -> Void
    ) throws -> String {
        try streamPlaintext(.file(source), password: password, entryPath: entryPath, progress: progress, to: output)
    }

    /// `streamPlaintext(fileAt:…)` for any source, e.g. a pipe.
    @discardableResult
    public func streamPlaintext(
        _ source: EncryptedSource,
        password: String,
        entryPath: String? = nil,
        progress: ProgressHandler? = nil,
        to output: (Data) throws -> Void
    ) throws -> String {
        try readPlaintext(
            of: try open(source, password: password),
            entryPath: entryPath, maximumByteCount: nil, progress: progress, to: output
        )
    }

    private func open(_ source: EncryptedSource, password: String) throws -> OpenedContainer {
        switch source {
        case .file(let url): return try OpenedContainer(source: url, password: password, keyDeriver: keyDeriver)
        case .handle(let input): return try OpenedContainer(input: input, password: password, keyDeriver: keyDeriver)
        }
    }

    private func readPlaintext(
        of container: OpenedContainer,
        entryPath: String?,
        maximumByteCount: UInt64?,
        progress: ProgressHandler?,
        to output: (Data) throws -> Void
    ) throws -> String {
        defer { container.close() }
        let fileName = try container.metadata.sanitizedFileName()
        guard BundleArchive.isBundleName(fileName) else {
            guard entryPath == nil else { throw EncryptionError.notAnArchive }
            if let maximumByteCount, container.metadata.originalByteCount > maximumByteCount {
                throw EncryptionError.tooLargeForPreview(limit: maximumByteCount)
            }
            try container.streamPlaintext(progress: progress, sink: output)
            return fileName
        }
        guard let entryPath else { throw EncryptionError.archiveEntryRequired }
        // The reader stores the closure, but only for the duration of this call.
        return try withoutActuallyEscaping(output) { output in
            let reader = BundleEntryReader(path: entryPath, maximumByteCount: maximumByteCount, output: output)
            let parser = BundleParser(sink: reader)
            try container.streamPlaintext(progress: progress) { try parser.consume($0) }
            try parser.finish()
            guard let entry = reader.found else { throw EncryptionError.noMatchingEntries }
            return entry.path
        }
    }

    /// Decrypts `source` into memory for previewing; nothing is written to disk.
    /// The size limit is checked against the authenticated metadata *before* any data is read.
    public func decryptInMemory(
        fileAt source: URL,
        password: String,
        maximumByteCount: UInt64 = defaultPreviewLimit
    ) throws -> DecryptedContent {
        let container = try open(.file(source), password: password)
        defer { container.close() }
        return try Self.readIntoMemory(container, maximumByteCount: maximumByteCount)
    }

    /// The size limit is checked against the authenticated metadata before any data is read.
    private static func readIntoMemory(_ container: OpenedContainer, maximumByteCount: UInt64) throws -> DecryptedContent {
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
            container: try open(.file(source), password: password)
        )
    }
}
