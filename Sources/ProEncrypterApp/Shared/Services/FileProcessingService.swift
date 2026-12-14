import EncryptionCore
import Foundation

/// User choices that apply to every file in a run.
struct ProcessingSettings: Sendable {
    var password: String
    /// `nil` means "save next to the original file".
    var outputDirectory: URL?
    var encryptionOptions: EncryptionOptions
    /// Key-derivation cost for newly encrypted files (decryption reads it from the file).
    var securityLevel: SecurityLevel
    /// Save the password of each encrypted output in the Keychain.
    var remembersPassword = false
    /// A second secret next to the password; never saved anywhere.
    var keyfile: Keyfile?
}

/// What can be learned about a file before processing it, without a password.
struct FileInspection: Equatable, Sendable {
    var operation: FileItem.Operation
    /// For encrypted files: the level read from the header.
    var securityLevel: SecurityLevel?
    /// For encrypted files: whether its password is saved in the Keychain.
    var hasRememberedPassword = false
    /// For encrypted files: whether it also needs a keyfile.
    var requiresKeyfile = false
}

/// The boundary between UI and the encryption engine. Abstracted so the view model
/// can be exercised with a fake implementation.
protocol FileProcessing: Sendable {
    func expandSelection(_ urls: [URL]) -> [URL]
    /// Decides what will happen to `url` and gathers what the row shows about it.
    func inspect(_ url: URL) -> FileInspection
    func forgetPassword(for url: URL)
    func process(
        _ url: URL,
        operation: FileItem.Operation,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL
    /// Checks the password and every byte of an encrypted file, writing nothing.
    func verify(
        _ url: URL,
        password: String,
        keyfile: Keyfile?,
        progress: @escaping ProgressHandler
    ) async throws -> VerifiedFileInfo
    /// Encrypts several files into one archive; decrypting it recreates them in a folder.
    func encryptArchive(
        _ urls: [URL],
        named name: String,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL
}

struct FileProcessingService: FileProcessing {
    typealias WorkflowFactory = @Sendable (SecurityLevel, Keyfile?) -> EncryptionWorkflow

    private let makeWorkflow: WorkflowFactory
    private let passwords: RememberedPasswords

    init(
        makeWorkflow: @escaping WorkflowFactory = { level, keyfile in
            let deriver = keyDeriver(keyfile: keyfile)
            return EncryptionWorkflow(
                encryptor: FileEncryptor(configuration: level.configuration, keyDeriver: deriver),
                decryptor: FileDecryptor(keyDeriver: deriver)
            )
        },
        passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault())
    ) {
        self.makeWorkflow = makeWorkflow
        self.passwords = passwords
    }

    func expandSelection(_ urls: [URL]) -> [URL] {
        FileCollector.collectFiles(from: urls)
    }

    func inspect(_ url: URL) -> FileInspection {
        // The magic bytes decide the operation, so a file with a damaged header is still offered
        // for decryption (and reports why it fails) rather than being encrypted a second time.
        guard EncryptedFileInspector.isEncryptedFile(at: url) else { return FileInspection(operation: .encrypt) }
        return FileInspection(
            operation: .decrypt,
            securityLevel: EncryptedFileInspector.securityLevel(at: url),
            hasRememberedPassword: passwords.hasPassword(forEncryptedFileAt: url),
            requiresKeyfile: EncryptedFileInspector.requiresKeyfile(at: url)
        )
    }

    func forgetPassword(for url: URL) {
        passwords.forgetPassword(forEncryptedFileAt: url)
    }

    func process(
        _ url: URL,
        operation: FileItem.Operation,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL {
        let directory = settings.outputDirectory ?? url.deletingLastPathComponent()
        let workflow = makeWorkflow(settings.securityLevel, settings.keyfile)
        let passwords = passwords

        return try await Self.runInBackground {
            switch operation {
            case .encrypt:
                let output = try workflow.encrypt(
                    fileAt: url,
                    into: directory,
                    password: settings.password,
                    options: settings.encryptionOptions,
                    progress: progress
                )
                Self.rememberPassword(of: output, settings: settings, in: passwords)
                return output
            case .decrypt:
                // A saved password is tried first; the typed one still works if it differs.
                let candidates = passwords.candidates(typed: settings.password, forEncryptedFileAt: url)
                return try PasswordCandidates.attempt(candidates) { password in
                    try workflow.decrypt(fileAt: url, into: directory, password: password, progress: progress)
                }
            }
        }
    }

    func verify(
        _ url: URL,
        password: String,
        keyfile: Keyfile?,
        progress: @escaping ProgressHandler
    ) async throws -> VerifiedFileInfo {
        let candidates = passwords.candidates(typed: password, forEncryptedFileAt: url)
        // The level only matters when encrypting; any one builds the right decryptor.
        let workflow = makeWorkflow(.standard, keyfile)
        return try await Self.runInBackground {
            try PasswordCandidates.attempt(candidates) { password in
                try workflow.verify(fileAt: url, password: password, progress: progress)
            }
        }
    }

    func encryptArchive(
        _ urls: [URL],
        named name: String,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL {
        guard let first = urls.first else { throw CocoaError(.fileNoSuchFile) }
        let directory = settings.outputDirectory ?? first.deletingLastPathComponent()
        let workflow = makeWorkflow(settings.securityLevel, settings.keyfile)
        let passwords = passwords

        return try await Self.runInBackground {
            let output = try workflow.encryptBundle(
                files: urls,
                named: name,
                into: directory,
                password: settings.password,
                options: settings.encryptionOptions,
                progress: progress
            )
            Self.rememberPassword(of: output, settings: settings, in: passwords)
            return output
        }
    }

    /// Best effort: the file is already safely encrypted, so a Keychain failure must not undo
    /// that — the user still knows the password they typed.
    private static func rememberPassword(of output: URL, settings: ProcessingSettings, in passwords: RememberedPasswords) {
        guard settings.remembersPassword else { return }
        try? passwords.remember(settings.password, forEncryptedFileAt: output)
    }

    /// Heavy, blocking work runs off the main actor; cancellation of the caller is forwarded.
    private static func runInBackground<Result: Sendable>(
        _ work: @escaping @Sendable () throws -> Result
    ) async throws -> Result {
        let task = Task.detached(priority: .userInitiated, operation: work)
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
