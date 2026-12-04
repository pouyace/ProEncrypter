import Foundation

/// Locks an encrypted file with a new password without ever writing its plaintext to disk.
///
/// The old container is decrypted record by record straight into a new one (via
/// `DecryptingByteSource`), with a fresh salt, nonce prefix and the encryptor's current security
/// level. The original name stored inside is kept exactly, so archives stay archives.
public struct PasswordChanger: Sendable {
    private let encryptor: FileEncryptor
    private let decryptor: FileDecryptor

    public init(encryptor: FileEncryptor = FileEncryptor(), decryptor: FileDecryptor = FileDecryptor()) {
        self.encryptor = encryptor
        self.decryptor = decryptor
    }

    /// The deriver that re-locks `url` with the same kind of protection it has now: a file that
    /// needs a keyfile keeps needing `keyfile`; a file that does not never gains a requirement,
    /// even if a keyfile happens to be selected.
    public static func keyDeriver(
        preservingRequirementOf url: URL,
        keyfile: Keyfile?,
        base: KeyDeriving = PBKDF2KeyDeriver()
    ) throws -> KeyDeriving {
        guard EncryptedFileInspector.requiresKeyfile(at: url) else { return base }
        guard let keyfile else { throw EncryptionError.keyfileRequired }
        return KeyfileKeyDeriver(keyfile: keyfile, base: base)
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
            try decryptor.verify(fileAt: staged, password: newPassword, progress: scaled(progress, from: 0.6, span: 0.4))
            _ = try FileManager.default.replaceItemAt(url, withItemAt: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
    }
}
