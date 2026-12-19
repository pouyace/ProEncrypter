import EncryptionCore
import Foundation

/// Encrypts and decrypts text blocks off the main actor (the KDF takes a moment).
protocol TextSealing: Sendable {
    func encrypt(_ text: String, password: String, securityLevel: SecurityLevel, style: BlockStyle, keyfile: Keyfile?) async throws -> String
    func decrypt(_ armoredText: String, password: String, keyfile: Keyfile?) async throws -> String
}

struct TextEncryptionService: TextSealing {
    typealias EncryptorFactory = @Sendable (SecurityLevel, Keyfile?) -> TextEncryptor

    private let makeEncryptor: EncryptorFactory

    init(makeEncryptor: @escaping EncryptorFactory = { level, keyfile in
        let deriver = keyDeriver(keyfile: keyfile)
        return TextEncryptor(
            encryptor: FileEncryptor(configuration: level.configuration, keyDeriver: deriver),
            decryptor: FileDecryptor(keyDeriver: deriver)
        )
    }) {
        self.makeEncryptor = makeEncryptor
    }

    func encrypt(_ text: String, password: String, securityLevel: SecurityLevel, style: BlockStyle, keyfile: Keyfile?) async throws -> String {
        let encryptor = makeEncryptor(securityLevel, keyfile)
        return try await Task.detached(priority: .userInitiated) {
            try encryptor.encrypt(text, password: password, style: style)
        }.value
    }

    func decrypt(_ armoredText: String, password: String, keyfile: Keyfile?) async throws -> String {
        // The level is read from the block itself; any factory output can decrypt it.
        let encryptor = makeEncryptor(.standard, keyfile)
        return try await Task.detached(priority: .userInitiated) {
            try encryptor.decrypt(armoredText, password: password)
        }.value
    }
}
