import XCTest
@testable import EncryptionCore

final class PasswordChangerTests: XCTestCase {
    private var workspace: URL!
    private let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)
    private var encryptor: FileEncryptor { FileEncryptor(configuration: configuration) }
    private var changer: PasswordChanger { PasswordChanger(encryptor: encryptor) }

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("PasswordChangerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testNewPasswordOpensTheFileAndTheOldOneNoLongerDoes() throws {
        // Several chunks, and sizes on both sides of a chunk boundary.
        for size in [0, 1, 64, 640, 1_000] {
            let original = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31) })
            let encrypted = try encrypt(original, name: "movie-\(size).mov", password: "old")
            let identifierBefore = EncryptedFileInspector.fileIdentifier(at: encrypted)

            try changer.changePassword(ofFileAt: encrypted, from: "old", to: "new")

            let content = try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "new")
            XCTAssertEqual(content.data, original, "size \(size)")
            XCTAssertEqual(content.fileName, "movie-\(size).mov", "The name inside is kept")
            XCTAssertThrowsError(try FileDecryptor().verify(fileAt: encrypted, password: "old")) {
                XCTAssertEqual($0 as? EncryptionError, .wrongPassword)
            }
            XCTAssertNotEqual(EncryptedFileInspector.fileIdentifier(at: encrypted), identifierBefore, "Fresh salt")
        }
        XCTAssertEqual(try visibleFiles().count, 5, "Changed in place, no extra copies")
    }

    func testWrongOldPasswordChangesNothing() throws {
        let encrypted = try encrypt(Data("secret".utf8), name: "a.txt", password: "right")
        let before = try Data(contentsOf: encrypted)

        XCTAssertThrowsError(try changer.changePassword(ofFileAt: encrypted, from: "wrong", to: "new")) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword)
        }
        XCTAssertEqual(try Data(contentsOf: encrypted), before)
        XCTAssertEqual(try allFiles(), [encrypted.lastPathComponent])
    }

    func testDamagedFileIsLeftAsItWasWithNoLeftovers() throws {
        let encrypted = try encrypt(Data(repeating: 7, count: 500), name: "b.bin", password: "old")
        var bytes = try Data(contentsOf: encrypted)
        bytes[bytes.count - 20] ^= 0xFF   // corrupt the last record
        try bytes.write(to: encrypted)

        XCTAssertThrowsError(try changer.changePassword(ofFileAt: encrypted, from: "old", to: "new")) {
            XCTAssertEqual($0 as? EncryptionError, .corruptedFile)
        }
        XCTAssertEqual(try Data(contentsOf: encrypted), bytes)
        XCTAssertEqual(try allFiles(), [encrypted.lastPathComponent], "The staged copy was removed")
    }

    func testEmptyNewPasswordIsRejectedBeforeReading() throws {
        let encrypted = try encrypt(Data("x".utf8), name: "x.txt", password: "old")
        XCTAssertThrowsError(try changer.changePassword(ofFileAt: encrypted, from: "old", to: "")) {
            XCTAssertEqual($0 as? EncryptionError, .emptyPassword)
        }
    }

    func testArchivesStayArchives() throws {
        let files = try ["one.txt", "two.txt"].map { name -> URL in
            let url = workspace.appendingPathComponent(name)
            try Data(name.utf8).write(to: url)
            return url
        }
        let archive = try encryptor.encryptBundle(files: files, named: "Pair", into: workspace, password: "old")
        try files.forEach { try FileManager.default.removeItem(at: $0) }

        try changer.changePassword(ofFileAt: archive, from: "old", to: "new")

        let folder = try FileDecryptor().decrypt(fileAt: archive, into: workspace, password: "new")
        XCTAssertEqual(folder.lastPathComponent, "Pair")
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("two.txt"), encoding: .utf8), "two.txt")
    }

    func testProgressIsMonotonicAndEndsAtOne() throws {
        let encrypted = try encrypt(Data(count: 1_000), name: "p.bin", password: "old")
        let recorder = ProgressValues()

        try changer.changePassword(ofFileAt: encrypted, from: "old", to: "new", progress: recorder.record)

        XCTAssertEqual(recorder.values.last ?? 0, 1, accuracy: 0.0001)
        XCTAssertEqual(recorder.values, recorder.values.sorted())
    }

    // MARK: - Helpers

    private func encrypt(_ data: Data, name: String, password: String) throws -> URL {
        let source = workspace.appendingPathComponent(name)
        try data.write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        return try encryptor.encrypt(fileAt: source, into: workspace, password: password)
    }

    private func allFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted()
    }

    private func visibleFiles() throws -> [String] {
        try allFiles().filter { !$0.hasPrefix(".") }
    }
}

private final class ProgressValues: @unchecked Sendable {
    private let lock = NSLock()
    private var _values: [Double] = []
    var values: [Double] { lock.lock(); defer { lock.unlock() }; return _values }
    func record(_ value: Double) { lock.lock(); _values.append(value); lock.unlock() }
}
