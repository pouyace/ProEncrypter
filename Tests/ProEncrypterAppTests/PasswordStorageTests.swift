import EncryptionCore
import XCTest
@testable import ProEncrypterApp

/// End-to-end through the real service and engine, with an in-memory vault instead of the Keychain.
final class FileProcessingServicePasswordTests: XCTestCase {
    private var workspace: URL!
    private var service: FileProcessingService!
    private var passwords: RememberedPasswords!

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("PasswordStorageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        passwords = RememberedPasswords(vault: InMemoryPasswordVault())
        service = FileProcessingService(
            makeWorkflow: { _ in
                EncryptionWorkflow(encryptor: FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000)))
            },
            passwords: passwords
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testSavedPasswordDecryptsWithoutTypingOne() async throws {
        let source = workspace.appendingPathComponent("diary.txt")
        try Data("dear diary".utf8).write(to: source)

        let encrypted = try await service.process(
            source, operation: .encrypt, settings: settings(password: "s3cret!", remember: true), progress: { _ in }
        )
        XCTAssertTrue(service.hasRememberedPassword(for: encrypted))

        let output = workspace.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var decryptSettings = settings(password: "", remember: false)
        decryptSettings.outputDirectory = output
        let decrypted = try await service.process(encrypted, operation: .decrypt, settings: decryptSettings, progress: { _ in })

        XCTAssertEqual(try String(contentsOf: decrypted, encoding: .utf8), "dear diary")
    }

    func testNothingIsSavedWhenTheOptionIsOff() async throws {
        let source = workspace.appendingPathComponent("a.txt")
        try Data("a".utf8).write(to: source)

        let encrypted = try await service.process(
            source, operation: .encrypt, settings: settings(password: "pw", remember: false), progress: { _ in }
        )
        XCTAssertFalse(service.hasRememberedPassword(for: encrypted))
    }

    func testArchivesRememberTheirPasswordAndCanBeForgotten() async throws {
        let files = try ["one.txt", "two.txt"].map { name -> URL in
            let url = workspace.appendingPathComponent(name)
            try Data(name.utf8).write(to: url)
            return url
        }
        let archive = try await service.encryptArchive(
            files, named: "Both", settings: settings(password: "pw", remember: true), progress: { _ in }
        )
        XCTAssertTrue(service.hasRememberedPassword(for: archive))

        service.forgetPassword(for: archive)
        XCTAssertFalse(service.hasRememberedPassword(for: archive))
    }

    private func settings(password: String, remember: Bool) -> ProcessingSettings {
        ProcessingSettings(
            password: password,
            outputDirectory: workspace,
            encryptionOptions: EncryptionOptions(),
            securityLevel: .standard,
            remembersPassword: remember
        )
    }
}

/// Talks to the real login Keychain under a throw-away service name.
final class KeychainPasswordVaultTests: XCTestCase {
    func testSaveReadUpdateAndRemove() throws {
        let vault = KeychainPasswordVault(service: "com.proencrypter.tests.\(UUID().uuidString)")
        let id = "file-\(UUID().uuidString)"
        do {
            try vault.save("first", for: id)
        } catch {
            throw XCTSkip("Keychain not available here: \(error.localizedDescription)")
        }
        defer { vault.removePassword(for: id) }

        XCTAssertTrue(vault.containsPassword(for: id))
        XCTAssertEqual(vault.password(for: id), "first")

        try vault.save("second", for: id)
        XCTAssertEqual(vault.password(for: id), "second", "Saving again replaces the entry")

        vault.removePassword(for: id)
        XCTAssertFalse(vault.containsPassword(for: id))
        XCTAssertNil(vault.password(for: id))
    }
}
