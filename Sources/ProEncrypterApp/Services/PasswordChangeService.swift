import EncryptionCore
import Foundation

/// Re-locks an encrypted file with a new password — or with the same one at a stronger level. Its own protocol (like `FilePreviewing`) so
/// the processing queue's interface does not grow with every feature.
protocol PasswordChanging: Sendable {
    /// `newPassword == nil` keeps the current password and only re-encrypts at `securityLevel`.
    func changePassword(
        of url: URL,
        from oldPassword: String,
        to newPassword: String?,
        securityLevel: SecurityLevel,
        remembersPassword: Bool,
        keyfile: Keyfile?,
        progress: ProgressHandler?
    ) async throws
}

struct PasswordChangeService: PasswordChanging {
    typealias ChangerFactory = @Sendable (SecurityLevel, KeyDeriving) -> PasswordChanger

    private let makeChanger: ChangerFactory
    private let baseDeriver: KeyDeriving
    private let passwords: RememberedPasswords

    init(
        makeChanger: @escaping ChangerFactory = { level, deriver in
            PasswordChanger(
                encryptor: FileEncryptor(configuration: level.configuration, keyDeriver: deriver),
                decryptor: FileDecryptor(keyDeriver: deriver)
            )
        },
        baseDeriver: KeyDeriving = PBKDF2KeyDeriver(),
        passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault())
    ) {
        self.makeChanger = makeChanger
        self.baseDeriver = baseDeriver
        self.passwords = passwords
    }

    func changePassword(
        of url: URL,
        from oldPassword: String,
        to newPassword: String?,
        securityLevel: SecurityLevel,
        remembersPassword: Bool,
        keyfile: Keyfile?,
        progress: ProgressHandler?
    ) async throws {
        let deriver = try PasswordChanger.keyDeriver(preservingRequirementOf: url, keyfile: keyfile, base: baseDeriver)
        let changer = makeChanger(securityLevel, deriver)
        let passwords = passwords

        let work = Task.detached(priority: .userInitiated) {
            // The file gets a new identity (fresh salt), so a saved entry must move with it.
            let previousIdentifier = EncryptedFileInspector.fileIdentifier(at: url)
            let wasSaved = passwords.hasPassword(forEncryptedFileAt: url)

            let candidates = passwords.candidates(typed: oldPassword, forEncryptedFileAt: url)
            // Returns the password the file ends up with (the old one when keeping it).
            let finalPassword = try PasswordCandidates.attempt(candidates) { old -> String in
                let new = newPassword ?? old
                try changer.changePassword(ofFileAt: url, from: old, to: new, progress: progress)
                return new
            }

            if let previousIdentifier {
                passwords.forgetPassword(identifier: previousIdentifier)
            }
            if wasSaved || remembersPassword {
                // Best effort, as when encrypting: the file itself is already safely re-locked.
                try? passwords.remember(finalPassword, forEncryptedFileAt: url)
            }
        }
        // Cancelling the caller stops re-encryption between chunks; the original stays intact.
        try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }
}
