import XCTest
@testable import EncryptionCore

final class RememberedPasswordsTests: XCTestCase {
    private var workspace: URL!
    private let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("RememberedPasswordsTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    // MARK: - File identifier

    func testIdentifierSurvivesRenameAndDiffersPerEncryption() throws {
        let source = try makeFile("photo.jpg")
        let first = try encrypt(source, password: "a")
        let second = try encrypt(source, password: "a")

        let id = try XCTUnwrap(EncryptedFileInspector.fileIdentifier(at: first))
        XCTAssertEqual(id.count, (KeyDerivationParameters.saltLength + EncryptedFileHeader.noncePrefixLength) * 2)
        XCTAssertNotEqual(id, EncryptedFileInspector.fileIdentifier(at: second), "Every encryption is unique")

        let renamed = workspace.appendingPathComponent("renamed.pxenc")
        try FileManager.default.moveItem(at: first, to: renamed)
        XCTAssertEqual(EncryptedFileInspector.fileIdentifier(at: renamed), id)
    }

    func testPlainFilesHaveNoIdentifier() throws {
        XCTAssertNil(EncryptedFileInspector.fileIdentifier(at: try makeFile("notes.txt")))
        XCTAssertNil(EncryptedFileInspector.fileIdentifier(at: workspace.appendingPathComponent("missing")))
    }

    // MARK: - Remembering

    func testRememberedPasswordIsOfferedFirst() throws {
        let passwords = RememberedPasswords(vault: InMemoryPasswordVault())
        let encrypted = try encrypt(try makeFile("a.txt"), password: "right")
        XCTAssertFalse(passwords.hasPassword(forEncryptedFileAt: encrypted))

        try passwords.remember("right", forEncryptedFileAt: encrypted)
        XCTAssertTrue(passwords.hasPassword(forEncryptedFileAt: encrypted))
        XCTAssertEqual(passwords.candidates(typed: "typed", forEncryptedFileAt: encrypted), ["right", "typed"])
        XCTAssertEqual(passwords.candidates(typed: "", forEncryptedFileAt: encrypted), ["right"])

        passwords.forgetPassword(forEncryptedFileAt: encrypted)
        XCTAssertFalse(passwords.hasPassword(forEncryptedFileAt: encrypted))
        XCTAssertEqual(passwords.candidates(typed: "typed", forEncryptedFileAt: encrypted), ["typed"])
    }

    func testRememberingAPlainFileFails() throws {
        let passwords = RememberedPasswords(vault: InMemoryPasswordVault())
        XCTAssertThrowsError(try passwords.remember("pw", forEncryptedFileAt: try makeFile("plain.txt"))) {
            XCTAssertEqual($0 as? EncryptionError, .notAnEncryptedFile)
        }
    }

    func testDecryptingWithCandidatesFallsBackToTheTypedPassword() throws {
        let passwords = RememberedPasswords(vault: InMemoryPasswordVault())
        let encrypted = try encrypt(try makeFile("a.txt"), password: "typed-right")
        // A stale entry (e.g. the user re-encrypted with a new password) must not block decryption.
        try passwords.remember("stale", forEncryptedFileAt: encrypted)

        let candidates = passwords.candidates(typed: "typed-right", forEncryptedFileAt: encrypted)
        let content = try PasswordCandidates.attempt(candidates) {
            try FileDecryptor().decryptInMemory(fileAt: encrypted, password: $0)
        }
        XCTAssertEqual(content.fileName, "a.txt")
    }

    // MARK: - Candidates

    func testUniqueDropsEmptyAndRepeatedPasswords() {
        XCTAssertEqual(PasswordCandidates.unique(["a", nil, "", "b", "a"]), ["a", "b"])
    }

    func testAttemptStopsAtFirstSuccessAndOnlySkipsWrongPasswords() throws {
        var tried: [String] = []
        let result = try PasswordCandidates.attempt(["x", "y", "z"]) { candidate -> String in
            tried.append(candidate)
            guard candidate == "y" else { throw EncryptionError.wrongPassword }
            return candidate
        }
        XCTAssertEqual(result, "y")
        XCTAssertEqual(tried, ["x", "y"])

        XCTAssertThrowsError(try PasswordCandidates.attempt(["x", "y"]) { _ in throw EncryptionError.corruptedFile }) {
            XCTAssertEqual($0 as? EncryptionError, .corruptedFile, "Damage is not retried with other passwords")
        }
        XCTAssertThrowsError(try PasswordCandidates.attempt([]) { $0 }) {
            XCTAssertEqual($0 as? EncryptionError, .emptyPassword)
        }
        XCTAssertThrowsError(try PasswordCandidates.attempt(["x", "y"]) { _ in throw EncryptionError.wrongPassword }) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword)
        }
    }

    // MARK: - Helpers

    private func makeFile(_ name: String) throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try Data("contents of \(name)".utf8).write(to: url)
        return url
    }

    private func encrypt(_ url: URL, password: String) throws -> URL {
        try FileEncryptor(configuration: configuration).encrypt(fileAt: url, into: workspace, password: password)
    }
}
