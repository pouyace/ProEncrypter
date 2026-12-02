import EncryptionCore
import XCTest
@testable import ProEncrypterApp

final class FileOpenQueueTests: XCTestCase {
    func testURLsOpenedBeforeAttachAreDeliveredOnAttach() {
        let queue = FileOpenQueue()
        let first = URL(fileURLWithPath: "/tmp/a.pxenc")
        queue.enqueue([first])

        var delivered: [[URL]] = []
        queue.attach { delivered.append($0) }
        XCTAssertEqual(delivered, [[first]])

        let second = URL(fileURLWithPath: "/tmp/b.jpg")
        queue.enqueue([second])
        XCTAssertEqual(delivered, [[first], [second]], "After attaching, URLs are delivered immediately")
    }

    func testNothingIsDeliveredTwice() {
        let queue = FileOpenQueue()
        queue.enqueue([URL(fileURLWithPath: "/tmp/a")])
        var count = 0
        queue.attach { count += $0.count }
        queue.attach { count += $0.count }
        XCTAssertEqual(count, 1)
    }
}

final class PreferencesStoreTests: XCTestCase {
    func testDefaultsWhenNothingSaved() {
        XCTAssertEqual(PreferencesStore(defaults: .ephemeral()).load(), Preferences())
    }

    func testRoundTripsAllFields() throws {
        let store = PreferencesStore(defaults: .ephemeral())
        let folder = FileManager.default.temporaryDirectory
        let saved = Preferences(
            outputDirectory: folder,
            hidesFileNames: true,
            removesOriginals: true,
            securityLevel: .maximum
        )
        store.save(saved)

        let loaded = store.load()
        XCTAssertEqual(loaded.hidesFileNames, true)
        XCTAssertEqual(loaded.removesOriginals, true)
        XCTAssertEqual(loaded.securityLevel, .maximum)
        XCTAssertEqual(loaded.outputDirectory?.standardizedFileURL.path, folder.standardizedFileURL.path)
    }

    func testMissingOutputFolderFallsBackToSameFolder() {
        let store = PreferencesStore(defaults: .ephemeral())
        store.save(Preferences(outputDirectory: URL(fileURLWithPath: "/definitely/not/here")))
        XCTAssertNil(store.load().outputDirectory)
    }
}
