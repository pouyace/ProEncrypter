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
    /// Encrypt for these people's public keys instead of the password. With more than one, each
    /// gets their own copy in a folder named after them ("For Sara").
    var recipients: [Recipient] = []
}

/// Someone to encrypt for: their key, and the name used for their folder.
struct Recipient: Equatable, Sendable {
    let name: String
    let card: PublicKeyCard

    /// "For Sara" — made safe as one folder name (no slashes or colons, never hidden).
    var folderName: String {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.newlines).union(.controlCharacters))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        // Appended, not interpolated, so no invisible bidi marks end up in a file name.
        return String(localized: "For") + " " + (cleaned.isEmpty ? String(localized: "Contact") : String(cleaned.prefix(100)))
    }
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
    /// For encrypted files: sealed for a person's key, so it opens with "My Key", not a password.
    var isForRecipient = false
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
    /// Who sent a file encrypted for My Key (nil for others). Trust it only once it has opened.
    func sender(ofEncryptedFileAt url: URL) -> PublicKeyCard?
    /// Encrypts several files into one archive; decrypting it recreates them in a folder.
    func encryptArchive(
        _ urls: [URL],
        named name: String,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL
}

extension FileProcessing {
    func sender(ofEncryptedFileAt url: URL) -> PublicKeyCard? { nil }
}

struct FileProcessingService: FileProcessing {
    typealias WorkflowFactory = @Sendable (SecurityLevel, KeyDeriving) -> EncryptionWorkflow
    /// The user's own private key, read when a file sent to them is opened.
    typealias IdentityProvider = @Sendable () throws -> IdentityKey

    /// My Key from the Keychain (made the first time it is needed).
    static let keychainIdentity: IdentityProvider = {
        try IdentityModel.loadOrCreate(in: KeychainPasswordVault(service: IdentityModel.defaultService))
    }

    private let makeWorkflow: WorkflowFactory
    private let passwords: RememberedPasswords
    private let identity: IdentityProvider

    init(
        makeWorkflow: @escaping WorkflowFactory = { level, deriver in
            EncryptionWorkflow(
                encryptor: FileEncryptor(configuration: level.configuration, keyDeriver: deriver),
                decryptor: FileDecryptor(keyDeriver: deriver)
            )
        },
        passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault()),
        identity: @escaping IdentityProvider = FileProcessingService.keychainIdentity
    ) {
        self.makeWorkflow = makeWorkflow
        self.passwords = passwords
        self.identity = identity
    }

    /// Recipient files ignore the password: a fixed placeholder goes in, the key does the work.
    private func encryptingWorkflow(_ settings: ProcessingSettings) throws -> (EncryptionWorkflow, password: String) {
        if let recipient = settings.recipients.first {
            // Signed with My Key so the person sees who sent it. A new deriver per output: each
            // file gets its own one-off key.
            let deriver = try RecipientKeyDeriver(recipient: recipient.card, sender: identity())
            return (makeWorkflow(settings.securityLevel, deriver),
                    RecipientKeyDeriver.placeholderPassword)
        }
        return (makeWorkflow(settings.securityLevel, keyDeriver(keyfile: settings.keyfile)), settings.password)
    }

    /// The workflow and the passwords to try for an encrypted file.
    private func openingWorkflow(for url: URL, typed: String, keyfile: Keyfile?) throws -> (EncryptionWorkflow, [String]) {
        let base = keyDeriver(keyfile: keyfile)
        // The level only matters when encrypting; any one builds the right decryptor.
        if EncryptedFileInspector.header(at: url)?.isForRecipient == true {
            let deriver = IdentityKeyDeriver(identity: try identity(), base: base)
            return (makeWorkflow(.standard, deriver), [RecipientKeyDeriver.placeholderPassword])
        }
        return (makeWorkflow(.standard, base), passwords.candidates(typed: typed, forEncryptedFileAt: url))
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
            requiresKeyfile: EncryptedFileInspector.requiresKeyfile(at: url),
            isForRecipient: EncryptedFileInspector.header(at: url)?.isForRecipient == true
        )
    }

    func sender(ofEncryptedFileAt url: URL) -> PublicKeyCard? {
        guard let header = EncryptedFileInspector.header(at: url), header.isForRecipient else { return nil }
        return (try? identity())?.sender(of: header)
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
        if operation == .encrypt, settings.recipients.count > 1 {
            return try await forEachRecipient(of: settings, besides: url, progress: progress) { single, progress in
                try await process(url, operation: .encrypt, settings: single, progress: progress)
            }
        }
        let directory = settings.outputDirectory ?? url.deletingLastPathComponent()
        let passwords = passwords
        let workflow: EncryptionWorkflow
        let password: String
        var candidates: [String] = []
        switch operation {
        case .encrypt:
            (workflow, password) = try encryptingWorkflow(settings)
        case .decrypt:
            // A saved password is tried first; the typed one still works if it differs.
            (workflow, candidates) = try openingWorkflow(for: url, typed: settings.password, keyfile: settings.keyfile)
            password = settings.password
        }

        return try await Self.runInBackground {
            switch operation {
            case .encrypt:
                let output = try workflow.encrypt(
                    fileAt: url,
                    into: directory,
                    password: password,
                    options: settings.encryptionOptions,
                    progress: progress
                )
                Self.rememberPassword(of: output, settings: settings, in: passwords)
                return output
            case .decrypt:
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
        let (workflow, candidates) = try openingWorkflow(for: url, typed: password, keyfile: keyfile)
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
        if settings.recipients.count > 1, let first = urls.first {
            return try await forEachRecipient(of: settings, besides: first, progress: progress) { single, progress in
                try await encryptArchive(urls, named: name, settings: single, progress: progress)
            }
        }
        guard let first = urls.first else { throw CocoaError(.fileNoSuchFile) }
        let directory = settings.outputDirectory ?? first.deletingLastPathComponent()
        let (workflow, password) = try encryptingWorkflow(settings)
        let passwords = passwords

        return try await Self.runInBackground {
            let output = try workflow.encryptBundle(
                files: urls,
                named: name,
                into: directory,
                password: password,
                options: settings.encryptionOptions,
                progress: progress
            )
            Self.rememberPassword(of: output, settings: settings, in: passwords)
            return output
        }
    }

    /// One copy per person, each in their own folder; returns the last copy. The originals are
    /// removed (if asked) only after the last copy, so every person gets one.
    private func forEachRecipient(
        of settings: ProcessingSettings,
        besides source: URL,
        progress: @escaping ProgressHandler,
        encrypt: (ProcessingSettings, @escaping ProgressHandler) async throws -> URL
    ) async throws -> URL {
        let base = settings.outputDirectory ?? source.deletingLastPathComponent()
        let count = settings.recipients.count
        var last: URL?
        for (index, recipient) in settings.recipients.enumerated() {
            try Task.checkCancellation()
            var single = settings
            single.recipients = [recipient]
            single.outputDirectory = base.appendingPathComponent(recipient.folderName, isDirectory: true)
            single.encryptionOptions.removesOriginal = settings.encryptionOptions.removesOriginal && index == count - 1
            try FileManager.default.createDirectory(at: single.outputDirectory!, withIntermediateDirectories: true)
            last = try await encrypt(single) { value in progress((Double(index) + value) / Double(count)) }
        }
        guard let last else { throw CocoaError(.fileNoSuchFile) }
        return last
    }

    /// Best effort: the file is already safely encrypted, so a Keychain failure must not undo
    /// that — the user still knows the password they typed.
    private static func rememberPassword(of output: URL, settings: ProcessingSettings, in passwords: RememberedPasswords) {
        // Nothing to remember for a person's key: the placeholder is not a secret.
        guard settings.remembersPassword, settings.recipients.isEmpty else { return }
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
