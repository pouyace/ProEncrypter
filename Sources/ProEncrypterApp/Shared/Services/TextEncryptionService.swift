import EncryptionCore
import Foundation

/// Encrypts and decrypts text blocks off the main actor (the KDF takes a moment).
protocol TextSealing: Sendable {
    /// With a `recipient`, the block is sealed for that person's key and `password` is ignored.
    func encrypt(
        _ text: String, password: String, securityLevel: SecurityLevel, style: BlockStyle,
        keyfile: Keyfile?, recipient: PublicKeyCard?
    ) async throws -> String
    /// A block sent to "My Key" opens with it; `password` is then ignored.
    func decrypt(_ armoredText: String, password: String, keyfile: Keyfile?) async throws -> String
    /// Who sent a block encrypted for My Key; trust it only once the block has decrypted.
    func sender(of armoredText: String) -> PublicKeyCard?
}

extension TextSealing {
    func sender(of armoredText: String) -> PublicKeyCard? { nil }
}

struct TextEncryptionService: TextSealing {
    /// Builds the engine for a level and the key derivation the service picked.
    typealias EncryptorFactory = @Sendable (SecurityLevel, KeyDeriving) -> TextEncryptor

    private let makeEncryptor: EncryptorFactory
    private let identity: FileProcessingService.IdentityProvider

    init(
        makeEncryptor: @escaping EncryptorFactory = { level, deriver in
            TextEncryptor(
                encryptor: FileEncryptor(configuration: level.configuration, keyDeriver: deriver),
                decryptor: FileDecryptor(keyDeriver: deriver)
            )
        },
        identity: @escaping FileProcessingService.IdentityProvider = FileProcessingService.keychainIdentity
    ) {
        self.makeEncryptor = makeEncryptor
        self.identity = identity
    }

    func encrypt(
        _ text: String, password: String, securityLevel: SecurityLevel, style: BlockStyle,
        keyfile: Keyfile?, recipient: PublicKeyCard?
    ) async throws -> String {
        let encryptor: TextEncryptor
        let key: String
        if let recipient {
            encryptor = makeEncryptor(securityLevel, try RecipientKeyDeriver(recipient: recipient, sender: identity()))
            key = RecipientKeyDeriver.placeholderPassword
        } else {
            encryptor = makeEncryptor(securityLevel, keyDeriver(keyfile: keyfile))
            key = password
        }
        return try await Task.detached(priority: .userInitiated) {
            try encryptor.encrypt(text, password: key, style: style)
        }.value
    }

    func sender(of armoredText: String) -> PublicKeyCard? {
        guard TextEncryptor.isForRecipient(armoredText), let identity = try? identity() else { return nil }
        return TextEncryptor.sender(of: armoredText, for: identity)
    }

    func decrypt(_ armoredText: String, password: String, keyfile: Keyfile?) async throws -> String {
        // The level is read from the block itself; any factory output can decrypt it.
        let base = keyDeriver(keyfile: keyfile)
        let encryptor: TextEncryptor
        let key: String
        if TextEncryptor.isForRecipient(armoredText) {
            encryptor = makeEncryptor(.standard, IdentityKeyDeriver(identity: try identity(), base: base))
            key = RecipientKeyDeriver.placeholderPassword
        } else {
            encryptor = makeEncryptor(.standard, base)
            key = password
        }
        return try await Task.detached(priority: .userInitiated) {
            try encryptor.decrypt(armoredText, password: key)
        }.value
    }
}
