import XCTest
@testable import EncryptionCore

final class BundleTests: XCTestCase {
    private var workspace: URL!
    private let password = "bundle-Pa55word"
    // Small chunks make archive entry boundaries straddle many records.
    private let encryptor = FileEncryptor(configuration: CryptoConfiguration(chunkSize: 37, iterations: 1_000))

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProEncrypterBundleTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testBundleRoundTripRecreatesEveryFileInAFolder() throws {
        let files = try [
            makeFile("a.jpg", bytes: 500),
            makeFile("empty.txt", bytes: 0),
            makeFile("clip.mov", bytes: 1_234)
        ]
        let encrypted = try encryptor.encryptBundle(files: files, named: "Holiday", into: workspace, password: password)
        XCTAssertEqual(encrypted.lastPathComponent, "Holiday.pxbundle.pxenc")

        let output = try makeDirectory("out")
        let folder = try FileDecryptor().decrypt(fileAt: encrypted, into: output, password: password)

        XCTAssertEqual(folder.lastPathComponent, "Holiday")
        for file in files {
            let restored = folder.appendingPathComponent(file.lastPathComponent)
            XCTAssertEqual(try Data(contentsOf: restored), try Data(contentsOf: file), file.lastPathComponent)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, files.count)
    }

    func testDuplicateNamesInsideABundleAreKeptApart() throws {
        let first = try makeFile("note.txt", bytes: 10)
        let otherFolder = try makeDirectory("other")
        let second = otherFolder.appendingPathComponent("note.txt")
        try Data(repeating: 7, count: 20).write(to: second)

        let encrypted = try encryptor.encryptBundle(files: [first, second], named: "Notes", into: workspace, password: password)
        let folder = try FileDecryptor().decrypt(fileAt: encrypted, into: try makeDirectory("out"), password: password)

        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(),
            ["note 2.txt", "note.txt"]
        )
    }

    func testBundleIsNotStoredInPlaintext() throws {
        let secret = workspace.appendingPathComponent("secret.txt")
        try Data(String(repeating: "CLASSIFIED ", count: 30).utf8).write(to: secret)
        let encrypted = try encryptor.encryptBundle(files: [secret], named: "Box", into: workspace, password: password)

        let bytes = try Data(contentsOf: encrypted)
        XCTAssertNil(bytes.range(of: Data("CLASSIFIED".utf8)))
        XCTAssertNil(bytes.range(of: Data("secret.txt".utf8)))
        XCTAssertNil(bytes.range(of: Data("PXBNDL".utf8)))
    }

    func testTamperedBundleLeavesNoPartialFolder() throws {
        let encrypted = try encryptor.encryptBundle(
            files: [try makeFile("x.bin", bytes: 300)], named: "Box", into: workspace, password: password
        )
        var bytes = try Data(contentsOf: encrypted)
        bytes[bytes.count - 20] ^= 0xFF
        try bytes.write(to: encrypted)

        let output = try makeDirectory("out")
        XCTAssertThrowsError(try FileDecryptor().decrypt(fileAt: encrypted, into: output, password: password))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: output.path), [])
    }

    func testWorkflowRemovesAllOriginalsOnlyAfterVerifying() throws {
        let disposer = RecordingBundleDisposer()
        let workflow = EncryptionWorkflow(encryptor: encryptor, disposer: disposer)
        let files = try [makeFile("1.txt", bytes: 5), makeFile("2.txt", bytes: 6)]

        try workflow.encryptBundle(
            files: files, named: "Both", into: workspace, password: password,
            options: EncryptionOptions(removesOriginal: true)
        )
        XCTAssertEqual(disposer.disposed, files)
    }

    func testExtractorRejectsPathTraversalNames() throws {
        var stream = BundleArchive.headerBytes(entryCount: 1)
        stream.append(BundleArchive.entryHeaderBytes(name: "../../evil.sh", size: 2))
        stream.append(Data([1, 2]))

        let output = try makeDirectory("out")
        let extractor = BundleExtractor(directory: output)
        try extractor.consume(stream)
        try extractor.finish()
        // The name is reduced to its last component and stays inside the folder.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: output.path), ["evil.sh"])
    }

    func testExtractorRejectsTruncatedStream() throws {
        var stream = BundleArchive.headerBytes(entryCount: 1)
        stream.append(BundleArchive.entryHeaderBytes(name: "a", size: 10))
        stream.append(Data([1, 2, 3]))

        let extractor = BundleExtractor(directory: try makeDirectory("out"))
        try extractor.consume(stream)
        XCTAssertThrowsError(try extractor.finish())
    }

    // MARK: - Helpers

    private func makeFile(_ name: String, bytes: Int) throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0 &* 31) }).write(to: url)
        return url
    }

    private func makeDirectory(_ name: String) throws -> URL {
        let url = workspace.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

private final class RecordingBundleDisposer: OriginalFileDisposing, @unchecked Sendable {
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
