import EncryptionCore
import Foundation

/// Decrypts an encrypted file into memory so it can be looked at without being saved.
protocol FilePreviewing: Sendable {
    func preview(_ url: URL, password: String, keyfile: Keyfile?) async throws -> DecryptedContent
}

struct FilePreviewService: FilePreviewing {
    private let passwords: RememberedPasswords

    init(passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault())) {
        self.passwords = passwords
    }

    func preview(_ url: URL, password: String, keyfile: Keyfile?) async throws -> DecryptedContent {
        let decryptor = FileDecryptor(keyDeriver: keyDeriver(keyfile: keyfile))
        let passwords = passwords
        // Key derivation is deliberately slow; keep it off the main actor.
        return try await Task.detached(priority: .userInitiated) {
            let candidates = passwords.candidates(typed: password, forEncryptedFileAt: url)
            return try PasswordCandidates.attempt(candidates) {
                try decryptor.decryptInMemory(fileAt: url, password: $0)
            }
        }.value
    }
}
