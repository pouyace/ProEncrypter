import AVFoundation
import CoreGraphics
import EncryptionCore
import PDFKit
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
        guard case .unsupported(let count) = FilePreview.classify(binary, fileExtension: "zip") else {
            return XCTFail("Expected unsupported")
        }
        XCTAssertEqual(count, 5)
    }

    func testCorruptImageFallsBackToUnsupported() {
        guard case .unsupported = FilePreview.classify(Data([1, 2, 3]), fileExtension: "png") else {
            return XCTFail("Expected unsupported")
        }
    }

    func testPDFIsParsedFromMemoryEvenWithoutItsExtension() {
        for fileExtension in ["pdf", ""] {
            guard case .pdf(let document) = FilePreview.classify(Self.onePagePDF(), fileExtension: fileExtension) else {
                return XCTFail("Expected a PDF for \"\(fileExtension)\"")
            }
            XCTAssertEqual(document.pageCount, 1)
        }
        guard case .unsupported = FilePreview.classify(Data([1, 2, 3]), fileExtension: "pdf") else {
            return XCTFail("A damaged PDF is not shown")
        }
    }

    func testAudioIsPlayableFromMemory() {
        guard case .audio(let player) = FilePreview.classify(Self.silentWAV(seconds: 0.5), fileExtension: "wav") else {
            return XCTFail("Expected audio")
        }
        XCTAssertEqual(player.duration, 0.5, accuracy: 0.05)
        XCTAssertEqual(AudioPreview.clock(65.7), Duration.seconds(65).formatted(.time(pattern: .minuteSecond)))
    }

    func testMoviesGetAnInMemoryPlayerAsset() throws {
        guard case .video(let video) = FilePreview.classify(Data(count: 64), fileExtension: "MP4") else {
            return XCTFail("Expected video")
        }
        XCTAssertEqual(video.asset.url.scheme, InMemoryVideo.scheme, "Never a file URL")
        XCTAssertNil(InMemoryVideo(data: Data(), fileExtension: "txt"))
    }

    func testVideoByteRangesAreClampedAndSliced() {
        XCTAssertEqual(InMemoryVideo.byteRange(offset: 0, length: 2, toEnd: false, total: 10), 0..<2)
        XCTAssertEqual(InMemoryVideo.byteRange(offset: 8, length: 5, toEnd: false, total: 10), 8..<10)
        XCTAssertEqual(InMemoryVideo.byteRange(offset: 3, length: 1, toEnd: true, total: 10), 3..<10)
        XCTAssertEqual(InMemoryVideo.byteRange(offset: 10, length: 1, toEnd: false, total: 10), 10..<10)
        XCTAssertNil(InMemoryVideo.byteRange(offset: 11, length: 1, toEnd: false, total: 10))
        XCTAssertNil(InMemoryVideo.byteRange(offset: -1, length: 1, toEnd: false, total: 10))
        XCTAssertEqual(InMemoryVideo.slices(of: 2..<9, size: 3), [2..<5, 5..<8, 8..<9])
        XCTAssertEqual(InMemoryVideo.slices(of: 4..<4, size: 3), [])
    }

    private static func onePagePDF() -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 200, height: 100)
        let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 10, y: 10, width: 50, height: 50))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    /// 16-bit mono PCM at 8 kHz, all zeros.
    private static func silentWAV(seconds: Double) -> Data {
        let sampleRate: UInt32 = 8_000
        let dataSize = UInt32(Double(sampleRate) * seconds) * 2
        var wav = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(contentsOf: Array("RIFF".utf8)); append(36 + dataSize)
        wav.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))                  // PCM, mono
        append(sampleRate); append(sampleRate * 2)            // byte rate
        append(UInt16(2)); append(UInt16(16))                 // block align, bits per sample
        wav.append(contentsOf: Array("data".utf8)); append(dataSize)
        wav.append(Data(count: Int(dataSize)))
        return wav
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
            remembersKeyfileLocation: true,
            removesOpenedCopiesOnClose: true,
            blockStyle: .persian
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
        XCTAssertEqual(loaded.removesOpenedCopiesOnClose, true)
        XCTAssertEqual(loaded.blockStyle, .persian)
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
