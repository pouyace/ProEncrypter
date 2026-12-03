import EncryptionCore
import Foundation

/// Re-locks an encrypted file with a new password. Its own protocol (like `FilePreviewing`) so
/// the processing queue's interface does not grow with every feature.
protocol PasswordChanging: Sendable {
    func changePassword(
        of url: URL,
        from oldPassword: String,
        to newPassword: String,
        securityLevel: SecurityLevel,
        remembersPassword: Bool
    ) async throws
}

struct PasswordChangeService: PasswordChanging {
    typealias ChangerFactory = @Sendable (SecurityLevel) -> PasswordChanger

    private let makeChanger: ChangerFactory
    private let passwords: RememberedPasswords

    init(
        makeChanger: @escaping ChangerFactory = { level in
            PasswordChanger(encryptor: FileEncryptor(configuration: level.configuration))
        },
        passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault())
    ) {
        self.makeChanger = makeChanger
        self.passwords = passwords
    }

    func changePassword(
        of url: URL,
        from oldPassword: String,
        to newPassword: String,
        securityLevel: SecurityLevel,
        remembersPassword: Bool
    ) async throws {
        let changer = makeChanger(securityLevel)
        let passwords = passwords

        try await Task.detached(priority: .userInitiated) {
            // The file gets a new identity (fresh salt), so a saved entry must move with it.
            let previousIdentifier = EncryptedFileInspector.fileIdentifier(at: url)
            let wasSaved = passwords.hasPassword(forEncryptedFileAt: url)

            let candidates = passwords.candidates(typed: oldPassword, forEncryptedFileAt: url)
            try PasswordCandidates.attempt(candidates) { old in
                try changer.changePassword(ofFileAt: url, from: old, to: newPassword)
            }

            if let previousIdentifier {
                passwords.forgetPassword(identifier: previousIdentifier)
            }
            if wasSaved || remembersPassword {
                // Best effort, as when encrypting: the file itself is already safely re-locked.
                try? passwords.remember(newPassword, forEncryptedFileAt: url)
            }
        }.value
    }
}
