import CryptoKit
import XCTest
@testable import EncryptionCore

final class WorkflowTests: XCTestCase {
    private var workspace: URL!
    private let password = "workflow-Pa55!"
    private let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProEncrypterWorkflowTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testVerifyAcceptsCorrectPasswordAndReportsMetadata() throws {
        let source = try makeFile("movie.mov", bytes: 500)
        let encrypted = try FileEncryptor(configuration: configuration)
            .encrypt(fileAt: source, into: workspace, password: password)

        let info = try FileDecryptor().verify(fileAt: encrypted, password: password)
        XCTAssertEqual(info, VerifiedFileInfo(originalFileName: "movie.mov", originalByteCount: 500))
    }

    func testVerifyRejectsWrongPasswordAndWritesNothing() throws {
        let encrypted = try FileEncryptor(configuration: configuration)
            .encrypt(fileAt: try makeFile("a.txt", bytes: 10), into: workspace, password: password)
        let before = try contents()

        XCTAssertThrowsError(try FileDecryptor().verify(fileAt: encrypted, password: "wrong")) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword)
        }
        XCTAssertEqual(try contents(), before)
    }

    func testRemovingOriginalHappensOnlyAfterVerification() throws {
        let disposer = RecordingDisposer()
        let workflow = EncryptionWorkflow(
            encryptor: FileEncryptor(configuration: configuration),
            disposer: disposer
        )
        let source = try makeFile("private.jpg", bytes: 300)

        let output = try workflow.encrypt(
            fileAt: source, into: workspace, password: password,
            options: EncryptionOptions(removesOriginal: true)
        )
        XCTAssertEqual(disposer.disposed, [source])
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path))
    }

    func testOriginalIsKeptByDefault() throws {
        let disposer = RecordingDisposer()
        let workflow = EncryptionWorkflow(encryptor: FileEncryptor(configuration: configuration), disposer: disposer)
        try workflow.encrypt(fileAt: try makeFile("keep.txt", bytes: 5), into: workspace, password: password)
        XCTAssertEqual(disposer.disposed, [])
    }

    func testOriginalIsKeptWhenVerificationFails() throws {
        let disposer = RecordingDisposer()
        let workflow = EncryptionWorkflow(
            encryptor: FileEncryptor(configuration: configuration),
            decryptor: FileDecryptor(keyDeriver: AlwaysWrongKeyDeriver()),
            disposer: disposer
        )
        let source = try makeFile("precious.txt", bytes: 50)

        XCTAssertThrowsError(try workflow.encrypt(
            fileAt: source, into: workspace, password: password,
            options: EncryptionOptions(removesOriginal: true)
        ))
        XCTAssertEqual(disposer.disposed, [])
        XCTAssertEqual(try contents(), ["precious.txt"], "Unverifiable output must be cleaned up")
    }

    // MARK: - In-memory preview

    func testDecryptInMemoryReturnsContentWithoutWritingFiles() throws {
        let source = try makeFile("note.txt", bytes: 300)
        let original = try Data(contentsOf: source)
        let encrypted = try FileEncryptor(configuration: configuration)
            .encrypt(fileAt: source, into: workspace, password: password)
        let before = try contents()

        let content = try FileDecryptor().decryptInMemory(fileAt: encrypted, password: password)
        XCTAssertEqual(content.fileName, "note.txt")
        XCTAssertEqual(content.data, original)
        XCTAssertEqual(try contents(), before)
    }

    func testDecryptInMemoryRefusesFilesOverTheLimit() throws {
        let encrypted = try FileEncryptor(configuration: configuration)
            .encrypt(fileAt: try makeFile("big.bin", bytes: 1_000), into: workspace, password: password)

        XCTAssertThrowsError(
            try FileDecryptor().decryptInMemory(fileAt: encrypted, password: password, maximumByteCount: 999)
        ) { XCTAssertEqual($0 as? EncryptionError, .tooLargeForPreview(limit: 999)) }
    }

    func testDecryptInMemoryRejectsWrongPassword() throws {
        let encrypted = try FileEncryptor(configuration: configuration)
            .encrypt(fileAt: try makeFile("x.txt", bytes: 10), into: workspace, password: password)
        XCTAssertThrowsError(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "nope")) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword)
        }
    }

    // MARK: - Helpers

    private func makeFile(_ name: String, bytes: Int) throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0) }).write(to: url)
        return url
    }

    private func contents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted()
    }
}

private final class RecordingDisposer: OriginalFileDisposing, @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []

    var disposed: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return urls
    }

    func dispose(of url: URL) throws {
        lock.lock()
        defer { lock.unlock() }
        urls.append(url)
    }
}

/// Derives a key from a different password, simulating a verification failure.
private struct AlwaysWrongKeyDeriver: KeyDeriving {
    func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        try PBKDF2KeyDeriver().deriveKey(from: password + "!", parameters: parameters)
    }
}
