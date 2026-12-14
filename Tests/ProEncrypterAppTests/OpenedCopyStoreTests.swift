import XCTest
@testable import ProEncrypterApp

final class OpenedCopyStoreTests: XCTestCase {
    private var store: OpenedCopyStore!

    override func setUp() {
        store = OpenedCopyStore(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("OpenedCopies-\(UUID().uuidString)", isDirectory: true)
        )
    }

    override func tearDown() {
        store.removeAll()
    }

    func testCopiesAreOwnerOnlyAndNeverClash() throws {
        let first = try store.write(Data("a".utf8), named: "note.txt")
        let second = try store.write(Data("b".utf8), named: "note.txt")

        XCTAssertNotEqual(first, second)
        XCTAssertEqual(first.lastPathComponent, "note.txt")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "b")
        XCTAssertEqual(try permissions(of: first), 0o600)
        XCTAssertEqual(try permissions(of: store.directory), 0o700)
        XCTAssertEqual(try permissions(of: first.deletingLastPathComponent()), 0o700)
    }

    func testRemoveAllDeletesEveryCopy() throws {
        let copy = try store.write(Data("a".utf8), named: "a.txt")
        XCTAssertTrue(store.hasCopies)

        store.removeAll()

        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertFalse(store.hasCopies)
    }

    private func permissions(of url: URL) throws -> Int {
        try XCTUnwrap(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
    }
}
