import EncryptionCore
import Foundation

/// Decrypts an encrypted file into memory so it can be looked at without being saved.
protocol FilePreviewing: Sendable {
    func preview(_ url: URL, password: String) async throws -> DecryptedContent
}

struct FilePreviewService: FilePreviewing {
    private let decryptor: FileDecryptor

    init(decryptor: FileDecryptor = FileDecryptor()) {
        self.decryptor = decryptor
    }

    func preview(_ url: URL, password: String) async throws -> DecryptedContent {
        let decryptor = decryptor
        // Key derivation is deliberately slow; keep it off the main actor.
        return try await Task.detached(priority: .userInitiated) {
            try decryptor.decryptInMemory(fileAt: url, password: password)
        }.value
    }
}
