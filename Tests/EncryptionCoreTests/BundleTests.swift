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

    func testSameNamesInDifferentFoldersKeepTheirFolders() throws {
        let first = try makeFile("note.txt", bytes: 10)
        let otherFolder = try makeDirectory("other")
        let second = otherFolder.appendingPathComponent("note.txt")
        try Data(repeating: 7, count: 20).write(to: second)

        let encrypted = try encryptor.encryptBundle(files: [first, second], named: "Notes", into: workspace, password: password)
        let folder = try FileDecryptor().decrypt(fileAt: encrypted, into: try makeDirectory("out"), password: password)

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["note.txt", "other"])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("other/note.txt")), Data(repeating: 7, count: 20))
    }

    func testNestedFoldersRoundTrip() throws {
        let trip = try makeDirectory("Trip")
        let day = try makeDirectory("Trip/Day 1/Morning")
        try Data("map".utf8).write(to: trip.appendingPathComponent("route.txt"))
        try Data("sea".utf8).write(to: day.appendingPathComponent("beach.txt"))
        let files = FileCollector.collectFiles(from: [trip])

        let encrypted = try encryptor.encryptBundle(files: files, named: "Holiday", into: workspace, password: password)
        let folder = try FileDecryptor().decrypt(fileAt: encrypted, into: try makeDirectory("out"), password: password)

        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("route.txt"), encoding: .utf8), "map")
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("Day 1/Morning/beach.txt"), encoding: .utf8), "sea")
    }

    func testEntryPathsAreRelativeToTheDeepestCommonFolder() {
        let paths = BundleArchive.entryPaths(for: [
            URL(fileURLWithPath: "/Users/me/Trip/route.txt"),
            URL(fileURLWithPath: "/Users/me/Trip/Day 1/beach.jpg"),
            URL(fileURLWithPath: "/Users/me/Trip/Day 2/x/y.jpg")
        ])
        XCTAssertEqual(paths, ["route.txt", "Day 1/beach.jpg", "Day 2/x/y.jpg"])
        XCTAssertEqual(BundleArchive.entryPaths(for: [URL(fileURLWithPath: "/a/b/c.txt")]), ["c.txt"])
        XCTAssertEqual(
            BundleArchive.entryPaths(for: [URL(fileURLWithPath: "/a/one/x"), URL(fileURLWithPath: "/a/two/x")]),
            ["one/x", "two/x"]
        )
    }

    func testFlatArchivesStayVersionOne() throws {
        let flat = try BundleByteSource(files: [try makeFile("a", bytes: 1), try makeFile("b", bytes: 1)])
        defer { flat.close() }
        XCTAssertEqual(try flat.read(upTo: 7).last, BundleArchive.flatVersion, "Older builds keep opening them")

        let sub = try makeDirectory("sub")
        try Data([1]).write(to: sub.appendingPathComponent("c"))
        let nested = try BundleByteSource(files: [workspace.appendingPathComponent("a"), sub.appendingPathComponent("c")])
        defer { nested.close() }
        XCTAssertEqual(try nested.read(upTo: 7).last, BundleArchive.nestedVersion)
    }

    func testNestedEntriesCannotLeaveTheFolder() throws {
        for name in ["../evil.sh", "a/../../evil.sh", "/etc/evil", "a//b", "a/./b"] {
            var stream = BundleArchive.headerBytes(entryCount: 1, version: BundleArchive.nestedVersion)
            stream.append(BundleArchive.entryHeaderBytes(name: name, size: 1))
            stream.append(Data([1]))
            let extractor = BundleExtractor(directory: try makeDirectory("out-\(UUID().uuidString)"))
            XCTAssertThrowsError(try extractor.consume(stream), name)
        }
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
        var stream = BundleArchive.headerBytes(entryCount: 1, version: BundleArchive.flatVersion)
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
        var stream = BundleArchive.headerBytes(entryCount: 1, version: BundleArchive.flatVersion)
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
