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
}

/// The boundary between UI and the encryption engine. Abstracted so the view model
/// can be exercised with a fake implementation.
protocol FileProcessing: Sendable {
    func expandSelection(_ urls: [URL]) -> [URL]
    func operation(for url: URL) -> FileItem.Operation
    func process(
        _ url: URL,
        operation: FileItem.Operation,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL
    /// Encrypts several files into one archive; decrypting it recreates them in a folder.
    func encryptArchive(
        _ urls: [URL],
        named name: String,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL
}

struct FileProcessingService: FileProcessing {
    typealias WorkflowFactory = @Sendable (SecurityLevel) -> EncryptionWorkflow

    private let makeWorkflow: WorkflowFactory

    init(makeWorkflow: @escaping WorkflowFactory = { level in
        EncryptionWorkflow(encryptor: FileEncryptor(configuration: level.configuration))
    }) {
        self.makeWorkflow = makeWorkflow
    }

    func expandSelection(_ urls: [URL]) -> [URL] {
        FileCollector.collectFiles(from: urls)
    }

    func operation(for url: URL) -> FileItem.Operation {
        EncryptedFileInspector.isEncryptedFile(at: url) ? .decrypt : .encrypt
    }

    func process(
        _ url: URL,
        operation: FileItem.Operation,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL {
        let directory = settings.outputDirectory ?? url.deletingLastPathComponent()
        let workflow = makeWorkflow(settings.securityLevel)

        return try await Self.runInBackground {
            switch operation {
            case .encrypt:
                return try workflow.encrypt(
                    fileAt: url,
                    into: directory,
                    password: settings.password,
                    options: settings.encryptionOptions,
                    progress: progress
                )
            case .decrypt:
                return try workflow.decrypt(
                    fileAt: url,
                    into: directory,
                    password: settings.password,
                    progress: progress
                )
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
        let workflow = makeWorkflow(settings.securityLevel)

        return try await Self.runInBackground {
            try workflow.encryptBundle(
                files: urls,
                named: name,
                into: directory,
                password: settings.password,
                options: settings.encryptionOptions,
                progress: progress
            )
        }
    }

    /// Heavy, blocking work runs off the main actor; cancellation of the caller is forwarded.
    private static func runInBackground(_ work: @escaping @Sendable () throws -> URL) async throws -> URL {
        let task = Task.detached(priority: .userInitiated, operation: work)
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
