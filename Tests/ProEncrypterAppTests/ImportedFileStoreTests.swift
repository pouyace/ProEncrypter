import XCTest
@testable import ProEncrypterApp

final class ImportedFileStoreTests: XCTestCase {
    private var store: ImportedFileStore!
    private var source: URL!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("Imported-\(UUID().uuidString)", isDirectory: true)
        store = ImportedFileStore(directory: base.appendingPathComponent("store", isDirectory: true))
        source = base.appendingPathComponent("picked", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: source.deletingLastPathComponent())
    }

    func testCopiesKeepTheirNamesAndNeverClash() throws {
        let photo = try write("photo", named: "IMG_0001.jpg")

        let result = store.importCopies(of: [photo, photo])

        XCTAssertEqual(result.failures, [])
        XCTAssertEqual(result.copies.count, 2)
        XCTAssertNotEqual(result.copies[0], result.copies[1])
        XCTAssertEqual(result.copies.map(\.lastPathComponent), ["IMG_0001.jpg", "IMG_0001.jpg"])
        XCTAssertEqual(try String(contentsOf: result.copies[1], encoding: .utf8), "photo")
        XCTAssertTrue(result.copies.allSatisfy(store.contains))
        XCTAssertFalse(store.contains(photo))
        let permissions = try FileManager.default.attributesOfItem(atPath: store.directory.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o700)
    }

    func testUnreadableFilesAreReportedByName() throws {
        let note = try write("note", named: "note.txt")
        let missing = source.appendingPathComponent("gone.mov")

        let result = store.importCopies(of: [missing, note])

        XCTAssertEqual(result.failures, ["gone.mov"])
        XCTAssertEqual(result.copies.map(\.lastPathComponent), ["note.txt"])
    }

    func testACopyCanBeRenamedButNeverLeavesItsFolder() throws {
        let shared = try write("clip", named: "tmp-4F2A.mov")

        let renamed = try store.importCopy(of: shared, named: "Holiday.mov")
        let escaped = try store.importCopy(of: shared, named: "../../Holiday.mov")
        let unnamed = try store.importCopy(of: shared, named: "..")

        XCTAssertEqual(renamed.lastPathComponent, "Holiday.mov")
        XCTAssertEqual(escaped.lastPathComponent, "Holiday.mov")
        XCTAssertTrue(store.contains(escaped))
        XCTAssertEqual(unnamed.lastPathComponent, "tmp-4F2A.mov")
    }

    func testSuggestedNamesKeepTheFileType() {
        let photo = URL(fileURLWithPath: "/tmp/IMG_0001.HEIC")

        XCTAssertEqual(ImportedFileStore.name(suggested: "Holiday", for: photo), "Holiday.HEIC")
        XCTAssertEqual(ImportedFileStore.name(suggested: "Holiday.heic", for: photo), "Holiday.heic")
        XCTAssertEqual(ImportedFileStore.name(suggested: "Notes", for: URL(fileURLWithPath: "/tmp/data")), "Notes")
        XCTAssertNil(ImportedFileStore.name(suggested: "", for: photo))
        XCTAssertNil(ImportedFileStore.name(suggested: nil, for: photo))
    }

    func testRemoveAllDeletesEveryCopy() throws {
        let copy = try store.importCopy(of: write("a", named: "a.txt"))
        XCTAssertTrue(store.hasCopies)

        store.removeAll()

        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertFalse(store.hasCopies)
    }

    private func write(_ text: String, named name: String) throws -> URL {
        let url = source.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }
}
