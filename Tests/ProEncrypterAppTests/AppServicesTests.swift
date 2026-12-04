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

final class BatchSummaryTests: XCTestCase {
    func testAllSuccessful() {
        let summary = BatchSummary(encrypted: 3, decrypted: 1)
        XCTAssertEqual(summary.title, "All done")
        XCTAssertEqual(summary.body, "3 files encrypted, 1 file decrypted.")
    }

    func testFailuresDominateTheTitle() {
        let summary = BatchSummary(encrypted: 1, failed: 2)
        XCTAssertEqual(summary.title, "Finished with 2 errors")
        XCTAssertEqual(summary.body, "1 file encrypted, 2 failed.")
    }

    func testFullyCancelledRun() {
        let summary = BatchSummary(cancelled: 4)
        XCTAssertEqual(summary.title, "Cancelled")
        XCTAssertEqual(summary.body, "4 cancelled.")
    }

    func testUpgradesAreCountedApart() {
        let summary = BatchSummary(decrypted: 1, upgraded: 2)
        XCTAssertEqual(summary.succeeded, 3)
        XCTAssertEqual(summary.body, "1 file decrypted, 2 files upgraded.")
    }

    func testRecordingOutcomes() {
        var summary = BatchSummary()
        summary.record(.succeeded, as: \.upgraded)
        summary.record(.succeeded, as: \.encrypted)
        summary.record(.failed, as: \.upgraded)
        summary.record(.cancelled, as: \.upgraded)
        XCTAssertEqual(summary, BatchSummary(encrypted: 1, upgraded: 1, failed: 1, cancelled: 1))
    }

    func testCountsItemsByStatusAndOperation() {
        let url = URL(fileURLWithPath: "/tmp/x")
        var items = [
            FileItem(url: url, operation: .encrypt, byteCount: 0),
            FileItem(url: url, operation: .decrypt, byteCount: 0),
            FileItem(url: url, operation: .encrypt, byteCount: 0)
        ]
        items[0].status = .completed(output: url)
        items[1].status = .completed(output: url)
        items[2].status = .failed(message: "boom")

        XCTAssertEqual(
            BatchSummary(items: items, duration: .seconds(5)),
            BatchSummary(encrypted: 1, decrypted: 1, failed: 1, duration: .seconds(5))
        )
    }
}

final class FilePreviewTests: XCTestCase {
    func testTextFilesBecomeText() {
        guard case .text(let text) = FilePreview.classify(Data("hello".utf8), fileExtension: "txt") else {
            return XCTFail("Expected text")
        }
        XCTAssertEqual(text, "hello")
    }

    func testUnknownExtensionWithUTF8IsShownAsText() {
        guard case .text = FilePreview.classify(Data("key=value".utf8), fileExtension: "") else {
            return XCTFail("Expected text")
        }
    }

    func testBinaryDataIsUnsupported() {
        let binary = Data([0xFF, 0xFE, 0x00, 0xD8, 0x00])
        guard case .unsupported(let count) = FilePreview.classify(binary, fileExtension: "mov") else {
            return XCTFail("Expected unsupported")
        }
        XCTAssertEqual(count, 5)
    }

    func testCorruptImageFallsBackToUnsupported() {
        guard case .unsupported = FilePreview.classify(Data([1, 2, 3]), fileExtension: "png") else {
            return XCTFail("Expected unsupported")
        }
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
            hidesFileSizes: true,
            removesOriginals: true,
            combinesIntoArchive: true,
            securityLevel: .maximum,
            remembersPasswords: true,
            passwordAutoClear: .never,
            remembersKeyfileLocation: true
        )
        store.save(saved)

        let loaded = store.load()
        XCTAssertEqual(loaded.hidesFileNames, true)
        XCTAssertEqual(loaded.hidesFileSizes, true)
        XCTAssertEqual(loaded.removesOriginals, true)
        XCTAssertEqual(loaded.combinesIntoArchive, true)
        XCTAssertEqual(loaded.securityLevel, .maximum)
        XCTAssertEqual(loaded.remembersPasswords, true)
        XCTAssertEqual(loaded.remembersKeyfileLocation, true)
        XCTAssertEqual(loaded.passwordAutoClear, .never, "'Never' (0) must not be mistaken for 'missing'")
        XCTAssertEqual(loaded.outputDirectory?.standardizedFileURL.path, folder.standardizedFileURL.path)
    }

    func testAutoClearDefaultsToFiveMinutes() {
        XCTAssertEqual(PreferencesStore(defaults: .ephemeral()).load().passwordAutoClear, .fiveMinutes)
        XCTAssertNil(PasswordAutoClear.never.timeout)
        XCTAssertEqual(PasswordAutoClear.fifteenMinutes.timeout, 900)
    }

    func testMissingOutputFolderFallsBackToSameFolder() {
        let store = PreferencesStore(defaults: .ephemeral())
        store.save(Preferences(outputDirectory: URL(fileURLWithPath: "/definitely/not/here")))
        XCTAssertNil(store.load().outputDirectory)
    }
}

final class AccessibilitySummaryTests: XCTestCase {
    func testSummarySpellsOutWhatTheBadgesShow() {
        var item = FileItem(url: URL(fileURLWithPath: "/tmp/secret.pxenc"), operation: .decrypt, byteCount: 0)
        item.securityLevel = .high
        item.hasRememberedPassword = true
        item.status = .processing(progress: 0.42)

        XCTAssertEqual(
            item.accessibilitySummary,
            "secret.pxenc, will be decrypted, \(item.formattedSize), High security, password saved in Keychain, 42 percent done"
        )
    }

    func testPlainPendingFileAndFailureMessage() {
        var item = FileItem(url: URL(fileURLWithPath: "/tmp/photo.jpg"), operation: .encrypt, byteCount: 0)
        XCTAssertTrue(item.accessibilitySummary.hasSuffix("will be encrypted, \(item.formattedSize), waiting"))

        item.status = .failed(message: "Disk full")
        XCTAssertTrue(item.accessibilitySummary.hasSuffix("failed: Disk full"))
    }
}
