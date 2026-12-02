import Foundation

/// How an original file is disposed of once its encrypted copy is verified.
public protocol OriginalFileDisposing: Sendable {
    func dispose(of url: URL) throws
}

/// Moves files to the user's Trash, so a mistake is always recoverable.
public struct TrashFileDisposer: OriginalFileDisposing {
    public init() {}

    public func dispose(of url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
}

/// High-level use cases built on top of `FileEncryptor` and `FileDecryptor`:
/// encrypt (optionally verify + remove the original), decrypt, and verify.
public struct EncryptionWorkflow: Sendable {
    private let encryptor: FileEncryptor
    private let decryptor: FileDecryptor
    private let disposer: OriginalFileDisposing

    public init(
        encryptor: FileEncryptor = FileEncryptor(),
        decryptor: FileDecryptor = FileDecryptor(),
        disposer: OriginalFileDisposing = TrashFileDisposer()
    ) {
        self.encryptor = encryptor
        self.decryptor = decryptor
        self.disposer = disposer
    }

    /// Encrypts `source`. When `options.removesOriginal` is set, the new file is read back and
    /// authenticated with the same password first; the original is only removed if that succeeds.
    @discardableResult
    public func encrypt(
        fileAt source: URL,
        into directory: URL,
        password: String,
        options: EncryptionOptions = EncryptionOptions(),
        progress: ProgressHandler? = nil
    ) throws -> URL {
        try encryptVerifyingIfNeeded(originals: [source], password: password, options: options, progress: progress) {
            try encryptor.encrypt(fileAt: source, into: directory, password: password, options: options, progress: $0)
        }
    }

    /// Packs `files` into one encrypted archive. With `options.removesOriginal`, every original is
    /// moved to the Trash only after the archive verifies.
    @discardableResult
    public func encryptBundle(
        files: [URL],
        named name: String,
        into directory: URL,
        password: String,
        options: EncryptionOptions = EncryptionOptions(),
        progress: ProgressHandler? = nil
    ) throws -> URL {
        try encryptVerifyingIfNeeded(originals: files, password: password, options: options, progress: progress) {
            try encryptor.encryptBundle(
                files: files, named: name, into: directory, password: password, options: options, progress: $0
            )
        }
    }

    /// Runs `encrypt`; when originals should be removed, first proves the output decrypts.
    private func encryptVerifyingIfNeeded(
        originals: [URL],
        password: String,
        options: EncryptionOptions,
        progress: ProgressHandler?,
        encrypt: (ProgressHandler?) throws -> URL
    ) throws -> URL {
        guard options.removesOriginal else { return try encrypt(progress) }

        // Two passes: encryption is the first half of the progress bar, verification the second.
        let output = try encrypt(Self.scaled(progress, from: 0, span: 0.5))
        do {
            try decryptor.verify(fileAt: output, password: password, progress: Self.scaled(progress, from: 0.5, span: 0.5))
        } catch {
            // Never keep a copy we could not read back; the originals stay untouched.
            try? FileManager.default.removeItem(at: output)
            throw error
        }
        for original in originals {
            try disposer.dispose(of: original)
        }
        return output
    }

    @discardableResult
    public func decrypt(
        fileAt source: URL,
        into directory: URL,
        password: String,
        progress: ProgressHandler? = nil
    ) throws -> URL {
        try decryptor.decrypt(fileAt: source, into: directory, password: password, progress: progress)
    }

    @discardableResult
    public func verify(fileAt source: URL, password: String, progress: ProgressHandler? = nil) throws -> VerifiedFileInfo {
        try decryptor.verify(fileAt: source, password: password, progress: progress)
    }

    /// Maps a 0…1 sub-task progress into `start…start+span` of the overall bar.
    private static func scaled(_ progress: ProgressHandler?, from start: Double, span: Double) -> ProgressHandler? {
        guard let progress else { return nil }
        return { @Sendable value in progress(start + value * span) }
    }
}
