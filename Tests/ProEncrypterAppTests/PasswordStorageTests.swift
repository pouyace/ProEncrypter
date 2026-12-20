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
            makeWorkflow: { _, deriver in
                EncryptionWorkflow(
                    encryptor: FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000), keyDeriver: deriver),
                    decryptor: FileDecryptor(keyDeriver: deriver)
                )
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
        XCTAssertTrue(service.inspect(encrypted).hasRememberedPassword)

        let output = workspace.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var decryptSettings = settings(password: "", remember: false)
        decryptSettings.outputDirectory = output
        let decrypted = try await service.process(encrypted, operation: .decrypt, settings: decryptSettings, progress: { _ in })

        XCTAssertEqual(try String(contentsOf: decrypted, encoding: .utf8), "dear diary")
    }

    func testVerifyChecksTheWholeFileAndWritesNothing() async throws {
        let source = workspace.appendingPathComponent("photo.jpg")
        try Data(repeating: 7, count: 500).write(to: source)
        let encrypted = try await service.process(
            source, operation: .encrypt, settings: settings(password: "pw", remember: false), progress: { _ in }
        )
        let before = try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted()

        let info = try await service.verify(encrypted, password: "pw", keyfile: nil, progress: { _ in })

        XCTAssertEqual(info, VerifiedFileInfo(originalFileName: "photo.jpg", originalByteCount: 500))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted(), before)
        do {
            _ = try await service.verify(encrypted, password: "wrong", keyfile: nil, progress: { _ in })
            XCTFail("A wrong password must not verify")
        } catch {
            XCTAssertEqual(error as? EncryptionError, .wrongPassword)
        }
    }

    func testKeyfileFilesNeedTheKeyfileEndToEnd() async throws {
        let source = workspace.appendingPathComponent("plan.txt")
        try Data("the plan".utf8).write(to: source)
        let keyfile = Keyfile(digest: Data(repeating: 7, count: 32))
        var withKeyfile = settings(password: "pw", remember: false)
        withKeyfile.keyfile = keyfile

        let encrypted = try await service.process(source, operation: .encrypt, settings: withKeyfile, progress: { _ in })

        XCTAssertTrue(service.inspect(encrypted).requiresKeyfile)
        _ = try await service.verify(encrypted, password: "pw", keyfile: keyfile, progress: { _ in })
        do {
            _ = try await service.verify(encrypted, password: "pw", keyfile: nil, progress: { _ in })
            XCTFail("The password alone must not open it")
        } catch {
            XCTAssertEqual(error as? EncryptionError, .keyfileRequired)
        }
    }

    func testInspectionTellsPlainFromEncryptedFiles() async throws {
        let source = workspace.appendingPathComponent("plain.txt")
        try Data("x".utf8).write(to: source)
        XCTAssertEqual(service.inspect(source), FileInspection(operation: .encrypt))

        let encrypted = try await service.process(
            source, operation: .encrypt, settings: settings(password: "pw", remember: true), progress: { _ in }
        )
        let inspection = service.inspect(encrypted)
        XCTAssertEqual(inspection.operation, .decrypt)
        XCTAssertTrue(inspection.hasRememberedPassword)
        XCTAssertNil(inspection.securityLevel, "1 000 test iterations are below every named level")
    }

    func testNothingIsSavedWhenTheOptionIsOff() async throws {
        let source = workspace.appendingPathComponent("a.txt")
        try Data("a".utf8).write(to: source)

        let encrypted = try await service.process(
            source, operation: .encrypt, settings: settings(password: "pw", remember: false), progress: { _ in }
        )
        XCTAssertFalse(service.inspect(encrypted).hasRememberedPassword)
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
        XCTAssertTrue(service.inspect(archive).hasRememberedPassword)

        service.forgetPassword(for: archive)
        XCTAssertFalse(service.inspect(archive).hasRememberedPassword)
    }

    func testFilesForAPersonNeedNoPasswordAndOpenOnlyWithTheirKey() async throws {
        let friend = IdentityKey.generate()
        let stranger = IdentityKey.generate()
        func service(for identity: IdentityKey) -> FileProcessingService {
            FileProcessingService(passwords: passwords, identity: { identity })
        }
        let source = workspace.appendingPathComponent("letter.txt")
        try Data("for you".utf8).write(to: source)

        var sealing = settings(password: "", remember: true)
        sealing.recipient = friend.publicCard
        let encrypted = try await service(for: stranger).process(source, operation: .encrypt, settings: sealing, progress: { _ in })
        let inspection = service(for: friend).inspect(encrypted)
        XCTAssertTrue(inspection.isForRecipient)
        XCTAssertFalse(inspection.hasRememberedPassword, "nothing secret to remember")
        XCTAssertEqual(service(for: friend).sender(ofEncryptedFileAt: encrypted), stranger.publicCard, "signed with the sender's My Key")
        XCTAssertNil(service(for: IdentityKey.generate()).sender(ofEncryptedFileAt: encrypted))

        do {
            _ = try await service(for: stranger).verify(encrypted, password: "", keyfile: nil, progress: { _ in })
            XCTFail("someone else's key must not open it")
        } catch {
            XCTAssertEqual(error as? EncryptionError, .notEncryptedForYou)
        }

        let output = workspace.appendingPathComponent("opened", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var opening = settings(password: "", remember: false)
        opening.outputDirectory = output
        let decrypted = try await service(for: friend).process(encrypted, operation: .decrypt, settings: opening, progress: { _ in })
        XCTAssertEqual(try String(contentsOf: decrypted, encoding: .utf8), "for you")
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

    func testProtectedItemsCarryAnAccessControlInsteadOfAnAccessibility() throws {
        let plain = try KeychainPasswordVault.newItemAttributes(requiresUserPresence: false)
        let protected = try KeychainPasswordVault.newItemAttributes(requiresUserPresence: true)

        XCTAssertEqual(plain[kSecAttrAccessible as String] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        XCTAssertNil(plain[kSecAttrAccessControl as String])
        XCTAssertNotNil(protected[kSecAttrAccessControl as String])
        XCTAssertNil(protected[kSecAttrAccessible as String], "Security rejects items that set both")
    }
}
