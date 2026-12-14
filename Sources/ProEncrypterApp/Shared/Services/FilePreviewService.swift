import EncryptionCore
import Foundation

/// Opens an encrypted file for looking at without saving it, and restores chosen archive entries.
protocol FilePreviewing: Sendable {
    func preview(_ url: URL, password: String, keyfile: Keyfile?) async throws -> PreviewContent
    /// Decrypts one file inside the archive at `url` into memory, by its path from the listing.
    func previewEntry(_ entryPath: String, of url: URL, password: String, keyfile: Keyfile?) async throws -> DecryptedContent
    /// Restores only `selection` from the archive at `url` into a folder inside `directory`.
    func extract(_ url: URL, selection: Set<String>, into directory: URL, password: String, keyfile: Keyfile?) async throws -> URL
}

struct FilePreviewService: FilePreviewing {
    private let passwords: RememberedPasswords

    init(passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault())) {
        self.passwords = passwords
    }

    func preview(_ url: URL, password: String, keyfile: Keyfile?) async throws -> PreviewContent {
        try await withPassword(password, keyfile: keyfile, for: url) { decryptor, password in
            try decryptor.openForPreview(fileAt: url, password: password)
        }
    }

    func previewEntry(_ entryPath: String, of url: URL, password: String, keyfile: Keyfile?) async throws -> DecryptedContent {
        try await withPassword(password, keyfile: keyfile, for: url) { decryptor, password in
            try decryptor.openEntryForPreview(fileAt: url, password: password, entryPath: entryPath)
        }
    }

    func extract(_ url: URL, selection: Set<String>, into directory: URL, password: String, keyfile: Keyfile?) async throws -> URL {
        try await withPassword(password, keyfile: keyfile, for: url) { decryptor, password in
            try decryptor.decrypt(fileAt: url, into: directory, password: password, selection: selection)
        }
    }

    /// Tries the typed password, then the saved one, off the main actor: key derivation is slow.
    private func withPassword<Result: Sendable>(
        _ password: String,
        keyfile: Keyfile?,
        for url: URL,
        _ work: @escaping @Sendable (FileDecryptor, String) throws -> Result
    ) async throws -> Result {
        let decryptor = FileDecryptor(keyDeriver: keyDeriver(keyfile: keyfile))
        let passwords = passwords
        return try await Task.detached(priority: .userInitiated) {
            let candidates = passwords.candidates(typed: password, forEncryptedFileAt: url)
            return try PasswordCandidates.attempt(candidates) { try work(decryptor, $0) }
        }.value
    }
}
