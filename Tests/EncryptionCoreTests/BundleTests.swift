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

    func testListingShowsPathsAndSizesWithoutWriting() throws {
        let encrypted = try makeTripArchive()
        let before = try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted()

        let entries = try FileDecryptor().listArchive(fileAt: encrypted, password: password)

        XCTAssertEqual(entries, [
            ArchiveEntry(path: "Day 1/beach.txt", byteCount: 3),
            ArchiveEntry(path: "Day 1/sun.txt", byteCount: 4),
            ArchiveEntry(path: "route.txt", byteCount: 3)
        ])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted(), before)
    }

    func testChosenEntriesAndFoldersAreTheOnlyOnesRestored() throws {
        let encrypted = try makeTripArchive()
        let folder = try FileDecryptor().decrypt(
            fileAt: encrypted, into: try makeDirectory("out"), password: password, selection: ["Day 1"]
        )
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["Day 1"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("Day 1").path).sorted(), ["beach.txt", "sun.txt"])

        let single = try FileDecryptor().decrypt(
            fileAt: encrypted, into: try makeDirectory("one"), password: password, selection: ["route.txt"]
        )
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: single.path), ["route.txt"])
    }

    func testSelectionsThatMatchNothingOrPlainFilesFail() throws {
        let encrypted = try makeTripArchive()
        let output = try makeDirectory("none")
        XCTAssertThrowsError(try FileDecryptor().decrypt(fileAt: encrypted, into: output, password: password, selection: ["Day"])) {
            XCTAssertEqual($0 as? EncryptionError, .noMatchingEntries, "A partial name is not a folder")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: output.path), [], "No empty folder left behind")

        let plain = try encryptor.encrypt(fileAt: try makeFile("lone.txt", bytes: 3), into: workspace, password: password)
        XCTAssertThrowsError(try FileDecryptor().listArchive(fileAt: plain, password: password)) {
            XCTAssertEqual($0 as? EncryptionError, .notAnArchive)
        }
        XCTAssertThrowsError(try FileDecryptor().decrypt(fileAt: plain, into: output, password: password, selection: ["x"])) {
            XCTAssertEqual($0 as? EncryptionError, .notAnArchive)
        }
    }

    func testPreviewOfAnArchiveListsItsEntriesAndAFileGivesItsBytes() throws {
        let encrypted = try makeTripArchive()
        let before = try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted()

        guard case .archive(let name, let entries) = try FileDecryptor().openForPreview(fileAt: encrypted, password: password) else {
            return XCTFail("Expected an archive listing")
        }
        XCTAssertFalse(name.hasSuffix(".pxbundle"), name)
        XCTAssertEqual(entries.map(\.path), ["Day 1/beach.txt", "Day 1/sun.txt", "route.txt"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: workspace.path).sorted(), before, "Nothing written")

        let plain = try encryptor.encrypt(fileAt: try makeFile("lone.txt", bytes: 3), into: workspace, password: password)
        guard case .file(let content) = try FileDecryptor().openForPreview(fileAt: plain, password: password) else {
            return XCTFail("Expected file content")
        }
        XCTAssertEqual(content.fileName, "lone.txt")
        XCTAssertEqual(content.data.count, 3)
    }

    func testOneEntryCanBePreviewedOrStreamedByItsPath() throws {
        let encrypted = try makeTripArchive()
        let decryptor = FileDecryptor()

        let sea = try decryptor.openEntryForPreview(fileAt: encrypted, password: password, entryPath: "Day 1/beach.txt")
        XCTAssertEqual(sea.fileName, "beach.txt")
        XCTAssertEqual(String(decoding: sea.data, as: UTF8.self), "sea")

        var streamed = Data()
        let path = try decryptor.streamPlaintext(fileAt: encrypted, password: password, entryPath: "route.txt") { streamed.append($0) }
        XCTAssertEqual(path, "route.txt")
        XCTAssertEqual(String(decoding: streamed, as: UTF8.self), "map")

        XCTAssertThrowsError(try decryptor.openEntryForPreview(fileAt: encrypted, password: password, entryPath: "Day 1")) {
            XCTAssertEqual($0 as? EncryptionError, .noMatchingEntries, "A folder is not a file")
        }
        XCTAssertThrowsError(try decryptor.streamPlaintext(fileAt: encrypted, password: password) { _ in }) {
            XCTAssertEqual($0 as? EncryptionError, .archiveEntryRequired)
        }
        XCTAssertThrowsError(
            try decryptor.openEntryForPreview(fileAt: encrypted, password: password, entryPath: "Day 1/sun.txt", maximumByteCount: 3)
        ) {
            XCTAssertEqual($0 as? EncryptionError, .tooLargeForPreview(limit: 3))
        }
    }

    func testPlainFilesStreamWholeAndRejectAnEntryPath() throws {
        let plain = try encryptor.encrypt(fileAt: try makeFile("lone.txt", bytes: 100), into: workspace, password: password)
        var streamed = Data()
        XCTAssertEqual(try FileDecryptor().streamPlaintext(fileAt: plain, password: password) { streamed.append($0) }, "lone.txt")
        XCTAssertEqual(streamed, try Data(contentsOf: workspace.appendingPathComponent("lone.txt")))
        XCTAssertThrowsError(try FileDecryptor().openEntryForPreview(fileAt: plain, password: password, entryPath: "x")) {
            XCTAssertEqual($0 as? EncryptionError, .notAnArchive)
        }
    }

    func testSelectionMatchesWholePathComponents() {
        let entry = ArchiveEntry(path: "Day 1/Morning/beach.txt", byteCount: 1)
        XCTAssertTrue(entry.isSelected(by: ["Day 1"]))
        XCTAssertTrue(entry.isSelected(by: ["Day 1/Morning"]))
        XCTAssertTrue(entry.isSelected(by: ["Day 1/Morning/beach.txt"]))
        XCTAssertFalse(entry.isSelected(by: ["Day"]))
        XCTAssertFalse(entry.isSelected(by: ["beach.txt"]))
    }

    func testNestedEntriesCannotLeaveTheFolder() throws {
        for name in ["../evil.sh", "a/../../evil.sh", "/etc/evil", "a//b", "a/./b"] {
            var stream = BundleArchive.headerBytes(entryCount: 1, version: BundleArchive.nestedVersion)
            stream.append(BundleArchive.entryHeaderBytes(name: name, size: 1))
            stream.append(Data([1]))
            let parser = BundleParser(sink: BundleExtractor(directory: try makeDirectory("out-\(UUID().uuidString)")))
            XCTAssertThrowsError(try parser.consume(stream), name)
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
        let parser = BundleParser(sink: BundleExtractor(directory: output))
        try parser.consume(stream)
        try parser.finish()
        // The name is reduced to its last component and stays inside the folder.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: output.path), ["evil.sh"])
    }

    func testExtractorRejectsTruncatedStream() throws {
        var stream = BundleArchive.headerBytes(entryCount: 1, version: BundleArchive.flatVersion)
        stream.append(BundleArchive.entryHeaderBytes(name: "a", size: 10))
        stream.append(Data([1, 2, 3]))

        let parser = BundleParser(sink: BundleExtractor(directory: try makeDirectory("out")))
        try parser.consume(stream)
        XCTAssertThrowsError(try parser.finish())
    }

    // MARK: - Helpers

    /// Trip/route.txt, Trip/Day 1/beach.txt and Trip/Day 1/sun.txt in one archive.
    private func makeTripArchive() throws -> URL {
        let trip = try makeDirectory("Trip")
        let day = try makeDirectory("Trip/Day 1")
        try Data("map".utf8).write(to: trip.appendingPathComponent("route.txt"))
        try Data("sea".utf8).write(to: day.appendingPathComponent("beach.txt"))
        try Data("warm".utf8).write(to: day.appendingPathComponent("sun.txt"))
        return try encryptor.encryptBundle(
            files: FileCollector.collectFiles(from: [trip]), named: "Trip", into: workspace, password: password
        )
    }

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
