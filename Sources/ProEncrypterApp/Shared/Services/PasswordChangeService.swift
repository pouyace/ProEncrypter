import EncryptionCore
import Foundation

/// One re-encryption of a file: what unlocks it now and how it should be locked afterwards.
struct PasswordChange: Sendable {
    /// Empty means "use the password saved in the Keychain".
    var oldPassword: String
    /// `nil` keeps the current password (an upgrade, or only a keyfile change).
    var newPassword: String?
    var securityLevel: SecurityLevel
    var remembersPassword: Bool
    /// The main window's keyfile, for files that need one now or afterwards.
    var keyfile: Keyfile?
    var keyfileChange: KeyfileChange = .keep
}

/// Re-locks an encrypted file with a new password, a stronger level, or with a keyfile added or
/// removed. Its own protocol (like `FilePreviewing`) so the processing queue's interface does not
/// grow with every feature.
protocol PasswordChanging: Sendable {
    func changePassword(of url: URL, _ change: PasswordChange, progress: ProgressHandler?) async throws
}

struct PasswordChangeService: PasswordChanging {
    /// Builds a changer for the level, opening with the first deriver and locking with the second.
    typealias ChangerFactory = @Sendable (SecurityLevel, _ opening: KeyDeriving, _ locking: KeyDeriving) -> PasswordChanger

    private let makeChanger: ChangerFactory
    private let baseDeriver: KeyDeriving
    private let passwords: RememberedPasswords

    init(
        makeChanger: @escaping ChangerFactory = { level, opening, locking in
            PasswordChanger(
                encryptor: FileEncryptor(configuration: level.configuration, keyDeriver: locking),
                decryptor: FileDecryptor(keyDeriver: opening)
            )
        },
        baseDeriver: KeyDeriving = PBKDF2KeyDeriver(),
        passwords: RememberedPasswords = RememberedPasswords(vault: KeychainPasswordVault())
    ) {
        self.makeChanger = makeChanger
        self.baseDeriver = baseDeriver
        self.passwords = passwords
    }

    func changePassword(of url: URL, _ change: PasswordChange, progress: ProgressHandler?) async throws {
        let derivers = try PasswordChanger.keyDerivers(
            for: url,
            keyfile: change.keyfile,
            change: change.keyfileChange,
            base: baseDeriver
        )
        let changer = makeChanger(change.securityLevel, derivers.opening, derivers.locking)
        let passwords = passwords

        let work = Task.detached(priority: .userInitiated) {
            // The file gets a new identity (fresh salt), so a saved entry must move with it.
            let previousIdentifier = EncryptedFileInspector.fileIdentifier(at: url)
            let wasSaved = passwords.hasPassword(forEncryptedFileAt: url)

            let candidates = passwords.candidates(typed: change.oldPassword, forEncryptedFileAt: url)
            // Returns the password the file ends up with (the old one when keeping it).
            let finalPassword = try PasswordCandidates.attempt(candidates) { old -> String in
                let new = change.newPassword ?? old
                try changer.changePassword(ofFileAt: url, from: old, to: new, progress: progress)
                return new
            }

            if let previousIdentifier {
                passwords.forgetPassword(identifier: previousIdentifier)
            }
            if wasSaved || change.remembersPassword {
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
