import EncryptionCore
import Foundation

/// The user's own key pair ("My Key"): created once, kept in the Keychain, and shown as a
/// public card to give to others so they can encrypt files for this user without a password.
@MainActor
final class IdentityModel: ObservableObject {
    /// The Keychain entry holding the private key, as base64.
    nonisolated static let account = "identity-key"
    nonisolated static let defaultService = "com.proencrypter.identity"

    @Published private(set) var card: PublicKeyCard?
    @Published private(set) var errorMessage: String?

    private let vault: PasswordVault

    init(vault: PasswordVault = KeychainPasswordVault(service: IdentityModel.defaultService)) {
        self.vault = vault
    }

    /// Loads the saved key, or makes one the first time. Never replaces a key that exists but
    /// cannot be read: files sent to it would become unreadable.
    func load() {
        guard card == nil else { return }
        do {
            card = try Self.loadOrCreate(in: vault).publicCard
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    nonisolated static func loadOrCreate(in vault: PasswordVault) throws -> IdentityKey {
        if let saved = vault.password(for: account) {
            guard let raw = Data(base64Encoded: saved) else { throw EncryptionError.invalidPublicKey }
            return try IdentityKey(rawRepresentation: raw)
        }
        guard !vault.containsPassword(for: account) else {
            // Present but unreadable (e.g. the Keychain is locked): try again later.
            throw EncryptionError.invalidPublicKey
        }
        let key = IdentityKey.generate()
        try vault.save(key.rawRepresentation.base64EncodedString(), for: account)
        return key
    }

    /// What to send: a short explanation and the key line, so a recipient knows what it is.
    var shareText: String? {
        card.map { String(localized: "My ProEncrypter key:") + " " + $0.text }
    }
}
