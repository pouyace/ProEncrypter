import Foundation

/// What re-encrypting a file does with its keyfile requirement.
public enum KeyfileChange: Sendable, CaseIterable {
    /// The file keeps needing a keyfile if it did, and does not start needing one if it did not.
    case keep
    /// Afterwards the file needs the selected keyfile as well as the password.
    case add
    /// Afterwards the password alone opens the file.
    case remove
}

/// Locks an encrypted file with a new password without ever writing its plaintext to disk.
///
/// The old container is decrypted record by record straight into a new one (via
/// `DecryptingByteSource`), with a fresh salt, nonce prefix and the encryptor's current security
/// level. The original name stored inside is kept exactly, so archives stay archives.
///
/// The decryptor opens the original; the new copy is written and verified with the encryptor's
/// key deriver, so the two may differ — that is how a keyfile is added or removed.
public struct PasswordChanger: Sendable {
    private let encryptor: FileEncryptor
    private let decryptor: FileDecryptor

    public init(encryptor: FileEncryptor = FileEncryptor(), decryptor: FileDecryptor = FileDecryptor()) {
        self.encryptor = encryptor
        self.decryptor = decryptor
    }

    /// The derivers that open `url` and re-lock it. With `.keep`, a file that needs a keyfile keeps
    /// needing `keyfile`, and one that does not never gains a requirement just because a keyfile
    /// happens to be selected; adding or removing one must be asked for explicitly.
    /// Throws `keyfileRequired` if either side needs a keyfile and none is given.
    public static func keyDerivers(
        for url: URL,
        keyfile: Keyfile?,
        change: KeyfileChange = .keep,
        base: KeyDeriving = PBKDF2KeyDeriver()
    ) throws -> (opening: KeyDeriving, locking: KeyDeriving) {
        let neededBefore = EncryptedFileInspector.requiresKeyfile(at: url)
        let neededAfter: Bool
        switch change {
        case .keep: neededAfter = neededBefore
        case .add: neededAfter = true
        case .remove: neededAfter = false
        }
        let withKeyfile = keyfile.map { KeyfileKeyDeriver(keyfile: $0, base: base) }
        func deriver(needingKeyfile: Bool) throws -> KeyDeriving {
            guard needingKeyfile else { return base }
            guard let withKeyfile else { throw EncryptionError.keyfileRequired }
            return withKeyfile
        }
        return (try deriver(needingKeyfile: neededBefore), try deriver(needingKeyfile: neededAfter))
    }

    /// Replaces the file at `url` with a copy that opens with `newPassword` only.
    ///
    /// The original stays untouched until the new copy has been completely written *and* verified
    /// with the new password; then the two are swapped in one step. On any failure (wrong old
    /// password, damage, cancellation, full disk) the original is left as it was and nothing else
    /// remains in the folder.
    public func changePassword(
        ofFileAt url: URL,
        from oldPassword: String,
        to newPassword: String,
        progress: ProgressHandler? = nil
    ) throws {
        guard !newPassword.isEmpty else { throw EncryptionError.emptyPassword }

        let source = try decryptor.plaintextSource(fileAt: url, password: oldPassword)
        // A hidden, unique name: the staged copy is invisible in Finder for its short life.
        let staged = try encryptor.encrypt(
            source: source,
            originalName: source.originalFileName,
            outputName: ".\(UUID().uuidString).reencrypting",
            into: url.deletingLastPathComponent(),
            password: newPassword,
            options: EncryptionOptions(hidesFileSize: source.isPadded),  // keep the size hidden if it was
            progress: scaled(progress, from: 0, span: 0.6)
        )
        do {
            try FileDecryptor(keyDeriver: encryptor.keyDeriver)
                .verify(fileAt: staged, password: newPassword, progress: scaled(progress, from: 0.6, span: 0.4))
            _ = try FileManager.default.replaceItemAt(url, withItemAt: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
    }
}
