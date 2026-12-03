import Foundation

/// Somewhere to keep passwords, keyed by an opaque identifier (the Keychain in the app).
public protocol PasswordVault: Sendable {
    func password(for identifier: String) -> String?
    /// Whether an entry exists, without reading the secret (so it never triggers a prompt).
    func containsPassword(for identifier: String) -> Bool
    func save(_ password: String, for identifier: String) throws
    func removePassword(for identifier: String)
}

/// Remembers the password of individual encrypted files.
///
/// Entries are keyed by `EncryptedFileInspector.fileIdentifier`, so a password belongs to exactly
/// one encryption of one file — not to a path, which can change or be reused.
public struct RememberedPasswords: Sendable {
    private let vault: PasswordVault

    public init(vault: PasswordVault) {
        self.vault = vault
    }

    public func remember(_ password: String, forEncryptedFileAt url: URL) throws {
        guard !password.isEmpty else { return }
        guard let identifier = EncryptedFileInspector.fileIdentifier(at: url) else {
            throw EncryptionError.notAnEncryptedFile
        }
        try vault.save(password, for: identifier)
    }

    public func hasPassword(forEncryptedFileAt url: URL) -> Bool {
        EncryptedFileInspector.fileIdentifier(at: url).map(vault.containsPassword(for:)) ?? false
    }

    public func forgetPassword(forEncryptedFileAt url: URL) {
        if let identifier = EncryptedFileInspector.fileIdentifier(at: url) {
            vault.removePassword(for: identifier)
        }
    }

    /// Forgets by identifier — for when the file at the old identity no longer exists,
    /// e.g. after its password was changed.
    public func forgetPassword(identifier: String) {
        vault.removePassword(for: identifier)
    }

    /// Passwords worth trying for `url`, most likely first: the remembered one, then the typed one.
    public func candidates(typed: String, forEncryptedFileAt url: URL) -> [String] {
        let remembered = EncryptedFileInspector.fileIdentifier(at: url).flatMap(vault.password(for:))
        return PasswordCandidates.unique([remembered, typed])
    }
}

/// Tries several passwords in turn, stopping at the first that works.
public enum PasswordCandidates {
    /// Non-empty passwords in their original order, without repeats.
    public static func unique(_ passwords: [String?]) -> [String] {
        var seen = Set<String>()
        return passwords.compactMap { $0 }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Runs `attempt` with each candidate. Only `wrongPassword` moves on to the next one; any other
    /// error (damage, cancellation, disk full) is reported straight away.
    public static func attempt<T>(_ candidates: [String], _ attempt: (String) throws -> T) throws -> T {
        guard !candidates.isEmpty else { throw EncryptionError.emptyPassword }
        for candidate in candidates.dropLast() {
            do {
                return try attempt(candidate)
            } catch EncryptionError.wrongPassword {
                continue
            }
        }
        return try attempt(candidates[candidates.count - 1])
    }
}

/// A vault that forgets everything when the process ends. Handy for tests and previews.
public final class InMemoryPasswordVault: PasswordVault, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: String] = [:]

    public init() {}

    public func password(for identifier: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return entries[identifier]
    }

    public func containsPassword(for identifier: String) -> Bool {
        password(for: identifier) != nil
    }

    public func save(_ password: String, for identifier: String) throws {
        lock.lock(); defer { lock.unlock() }
        entries[identifier] = password
    }

    public func removePassword(for identifier: String) {
        lock.lock(); defer { lock.unlock() }
        entries[identifier] = nil
    }
}
