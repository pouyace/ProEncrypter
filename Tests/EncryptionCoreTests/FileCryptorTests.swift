import XCTest
@testable import EncryptionCore

final class FileCryptorTests: XCTestCase {
    private var workspace: URL!
    // Tiny chunks and few iterations keep tests fast while exercising multi-chunk paths.
    private let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)
    private let password = "correct horse battery staple"

    private var encryptor: FileEncryptor { FileEncryptor(configuration: configuration) }
    private let decryptor = FileDecryptor()

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProEncrypterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    // MARK: - Round trips

    func testRoundTripPreservesContentForVariousSizes() throws {
        for size in [0, 1, 63, 64, 65, 128, 1_000, 10_000] {
            let original = randomBytes(size)
            let restored = try roundTrip(original, name: "file-\(size).bin")
            XCTAssertEqual(restored, original, "Mismatch for size \(size)")
        }
    }

    func testDataWithoutAFileIsStoredUnderItsGivenName() throws {
        let original = randomBytes(200)
        let encrypted = try encryptor.encrypt(data: original, named: "piped.log", into: workspace, password: password)
        XCTAssertEqual(encrypted.lastPathComponent, "piped.log.pxenc")

        let restored = try decryptor.decryptInMemory(fileAt: encrypted, password: password)
        XCTAssertEqual(restored.fileName, "piped.log")
        XCTAssertEqual(restored.data, original)

        for badName in ["", "a/b", "..", "x.pxbundle", " padded "] {
            XCTAssertThrowsError(try encryptor.encrypt(data: original, named: badName, into: workspace, password: password), badName) {
                XCTAssertEqual($0 as? EncryptionError, .invalidFileName, badName)
            }
        }
    }

    func testDecryptsFromAHandleReadOnceFrontToBack() throws {
        let original = randomBytes(1_000)
        let encrypted = try encryptor.encrypt(data: original, named: "stream.bin", into: workspace, password: password)

        // A real pipe proves nothing seeks: the writer fills it while the decryptor reads.
        let pipe = Pipe()
        let bytes = try Data(contentsOf: encrypted)
        let writer = Thread {
            pipe.fileHandleForWriting.write(bytes)
            try? pipe.fileHandleForWriting.close()
        }
        writer.start()
        let restored = try decryptor.decrypt(.handle(pipe.fileHandleForReading), into: try makeDirectory("out"), password: password)

        XCTAssertEqual(restored.lastPathComponent, "stream.bin")
        XCTAssertEqual(try Data(contentsOf: restored), original)
    }

    func testDecryptionRestoresOriginalFileName() throws {
        let source = try makeFile(named: "holiday photo.jpg", contents: randomBytes(300))
        let encrypted = try encryptor.encrypt(fileAt: source, into: workspace, password: password)
        XCTAssertEqual(encrypted.lastPathComponent, "holiday photo.jpg.pxenc")

        let outputDirectory = try makeDirectory("out")
        let restored = try decryptor.decrypt(fileAt: encrypted, into: outputDirectory, password: password)
        XCTAssertEqual(restored.lastPathComponent, "holiday photo.jpg")
    }

    func testEncryptedOutputDoesNotContainPlaintextOrFileName() throws {
        let secret = Data(String(repeating: "TOP SECRET ", count: 20).utf8)
        let source = try makeFile(named: "diary.txt", contents: secret)
        let encrypted = try encryptor.encrypt(fileAt: source, into: workspace, password: password)
        let bytes = try Data(contentsOf: encrypted)

        XCTAssertNil(bytes.range(of: Data("TOP SECRET".utf8)))
        XCTAssertNil(bytes.range(of: Data("diary".utf8)))
    }

    func testEncryptingSameFileTwiceProducesDifferentOutput() throws {
        let source = try makeFile(named: "a.txt", contents: randomBytes(200))
        let first = try Data(contentsOf: try encryptor.encrypt(fileAt: source, into: workspace, password: password))
        let second = try Data(contentsOf: try encryptor.encrypt(fileAt: source, into: workspace, password: password))
        XCTAssertNotEqual(first, second)
    }

    func testExistingFilesAreNeverOverwritten() throws {
        let source = try makeFile(named: "note.txt", contents: Data("hello".utf8))
        let first = try encryptor.encrypt(fileAt: source, into: workspace, password: password)
        let second = try encryptor.encrypt(fileAt: source, into: workspace, password: password)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(second.lastPathComponent, "note.txt 2.pxenc")
    }

    func testProgressReachesCompletion() throws {
        let source = try makeFile(named: "p.bin", contents: randomBytes(1_000))
        let recorder = ProgressRecorder()
        try encryptor.encrypt(fileAt: source, into: workspace, password: password, progress: recorder.record)
        XCTAssertEqual(recorder.values.last, 1)
        XCTAssertEqual(recorder.values, recorder.values.sorted())
    }

    // MARK: - Failures

    func testWrongPasswordIsRejected() throws {
        let encrypted = try encryptFile(randomBytes(100))
        XCTAssertThrowsError(
            try decryptor.decrypt(fileAt: encrypted, into: try makeDirectory("out"), password: "nope")
        ) { XCTAssertEqual($0 as? EncryptionError, .wrongPassword) }
    }

    func testEmptyPasswordIsRejected() throws {
        let source = try makeFile(named: "x", contents: Data([1]))
        XCTAssertThrowsError(try encryptor.encrypt(fileAt: source, into: workspace, password: "")) {
            XCTAssertEqual($0 as? EncryptionError, .emptyPassword)
        }
    }

    func testTamperedCiphertextIsDetected() throws {
        let encrypted = try encryptFile(randomBytes(500))
        var bytes = try Data(contentsOf: encrypted)
        bytes[bytes.count - 30] ^= 0xFF
        try bytes.write(to: encrypted)

        XCTAssertThrowsError(
            try decryptor.decrypt(fileAt: encrypted, into: try makeDirectory("out"), password: password)
        ) { XCTAssertEqual($0 as? EncryptionError, .corruptedFile) }
    }

    func testTruncatedFileIsDetected() throws {
        let encrypted = try encryptFile(randomBytes(500))
        let bytes = try Data(contentsOf: encrypted)
        // Cut exactly at a record boundary: drop the final record (5-byte prefix + 52 + 16 tag).
        try bytes.prefix(bytes.count - (5 + 500 % 64 + 16)).write(to: encrypted)

        XCTAssertThrowsError(
            try decryptor.decrypt(fileAt: encrypted, into: try makeDirectory("out"), password: password)
        ) { XCTAssertEqual($0 as? EncryptionError, .corruptedFile) }
    }

    func testFailedDecryptionLeavesNoPartialOutput() throws {
        let encrypted = try encryptFile(randomBytes(500))
        var bytes = try Data(contentsOf: encrypted)
        bytes[bytes.count - 1] ^= 0x01
        try bytes.write(to: encrypted)

        let outputDirectory = try makeDirectory("out")
        XCTAssertThrowsError(try decryptor.decrypt(fileAt: encrypted, into: outputDirectory, password: password))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: outputDirectory.path), [])
    }

    func testPlainFileIsNotRecognisedAsEncrypted() throws {
        let plain = try makeFile(named: "plain.txt", contents: Data("just text".utf8))
        XCTAssertFalse(EncryptedFileInspector.isEncryptedFile(at: plain))
        XCTAssertThrowsError(
            try decryptor.decrypt(fileAt: plain, into: workspace, password: password)
        ) { XCTAssertEqual($0 as? EncryptionError, .notAnEncryptedFile) }
    }

    func testEncryptedFileIsRecognised() throws {
        XCTAssertTrue(EncryptedFileInspector.isEncryptedFile(at: try encryptFile(Data("hi".utf8))))
    }

    // MARK: - Helpers

    private func roundTrip(_ data: Data, name: String) throws -> Data {
        let source = try makeFile(named: name, contents: data)
        let encrypted = try encryptor.encrypt(fileAt: source, into: workspace, password: password)
        let restored = try decryptor.decrypt(fileAt: encrypted, into: try makeDirectory(UUID().uuidString), password: password)
        return try Data(contentsOf: restored)
    }

    private func encryptFile(_ data: Data) throws -> URL {
        let source = try makeFile(named: "\(UUID().uuidString).bin", contents: data)
        return try encryptor.encrypt(fileAt: source, into: workspace, password: password)
    }

    private func makeFile(named name: String, contents: Data) throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try contents.write(to: url)
        return url
    }

    private func makeDirectory(_ name: String) throws -> URL {
        let url = workspace.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func randomBytes(_ count: Int) -> Data {
        Data((0..<count).map { _ in UInt8.random(in: .min ... .max) })
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Double] = []

    var values: [Double] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func record(_ value: Double) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(value)
    }
}
