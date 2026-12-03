import EncryptionCore
import Foundation

/// Encrypts and decrypts armored text blocks off the main actor (the KDF takes a moment).
protocol TextSealing: Sendable {
    func encrypt(_ text: String, password: String, securityLevel: SecurityLevel) async throws -> String
    func decrypt(_ armoredText: String, password: String) async throws -> String
}

struct TextEncryptionService: TextSealing {
    typealias EncryptorFactory = @Sendable (SecurityLevel) -> TextEncryptor

    private let makeEncryptor: EncryptorFactory

    init(makeEncryptor: @escaping EncryptorFactory = { level in
        TextEncryptor(encryptor: FileEncryptor(configuration: level.configuration))
    }) {
        self.makeEncryptor = makeEncryptor
    }

    func encrypt(_ text: String, password: String, securityLevel: SecurityLevel) async throws -> String {
        let encryptor = makeEncryptor(securityLevel)
        return try await Task.detached(priority: .userInitiated) {
            try encryptor.encrypt(text, password: password)
        }.value
    }

    func decrypt(_ armoredText: String, password: String) async throws -> String {
        // The level is read from the block itself; any factory output can decrypt it.
        let encryptor = makeEncryptor(.standard)
        return try await Task.detached(priority: .userInitiated) {
            try encryptor.decrypt(armoredText, password: password)
        }.value
    }
}
