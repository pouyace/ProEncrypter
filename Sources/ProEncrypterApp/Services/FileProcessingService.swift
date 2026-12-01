import EncryptionCore
import Foundation

/// User choices that apply to every file in a run.
struct ProcessingSettings: Sendable {
    var password: String
    /// `nil` means "save next to the original file".
    var outputDirectory: URL?
    var encryptionOptions: EncryptionOptions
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
}

struct FileProcessingService: FileProcessing {
    private let encryptor: FileEncryptor
    private let decryptor: FileDecryptor

    init(encryptor: FileEncryptor = FileEncryptor(), decryptor: FileDecryptor = FileDecryptor()) {
        self.encryptor = encryptor
        self.decryptor = decryptor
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
        let encryptor = encryptor
        let decryptor = decryptor

        // Heavy, blocking work runs off the main actor; cancellation is forwarded.
        let work = Task.detached(priority: .userInitiated) { () throws -> URL in
            switch operation {
            case .encrypt:
                return try encryptor.encrypt(
                    fileAt: url,
                    into: directory,
                    password: settings.password,
                    options: settings.encryptionOptions,
                    progress: progress
                )
            case .decrypt:
                return try decryptor.decrypt(
                    fileAt: url,
                    into: directory,
                    password: settings.password,
                    progress: progress
                )
            }
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }
}
