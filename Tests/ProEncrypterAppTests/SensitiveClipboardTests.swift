import AppKit
import XCTest
@testable import ProEncrypterApp

@MainActor
final class SensitiveClipboardTests: XCTestCase {
    private var pasteboard: FakePasteboard!
    private var pending: [(delay: TimeInterval, work: @MainActor () -> Void)] = []
    private var clipboard: SensitiveClipboard!

    override func setUp() async throws {
        pasteboard = FakePasteboard()
        pending = []
        clipboard = SensitiveClipboard(pasteboard: pasteboard!) { [unowned self] delay, work in
            self.pending.append((delay, work))
        }
    }

    func testSecretsAreConcealedAndClearedAfterAMinute() {
        clipboard.copy("hunter2")

        XCTAssertEqual(pasteboard.contents[.string], "hunter2")
        XCTAssertNotNil(pasteboard.contents[SensitiveClipboard.concealedType], "Clipboard managers skip it")
        XCTAssertEqual(pending.map(\.delay), [SensitiveClipboard.clearDelay])

        pending.removeFirst().work()
        XCTAssertTrue(pasteboard.contents.isEmpty)
    }

    func testSomethingCopiedLaterIsLeftAlone() {
        clipboard.copy("hunter2")
        pasteboard.clearContents()
        pasteboard.setString("shopping list", forType: .string)

        pending.removeFirst().work()

        XCTAssertEqual(pasteboard.contents[.string], "shopping list")
    }

    func testEncryptedBlocksStay() {
        clipboard.copy("-----BEGIN PROENCRYPTER MESSAGE-----", sensitive: false)
        XCTAssertNil(pasteboard.contents[SensitiveClipboard.concealedType])
        XCTAssertTrue(pending.isEmpty)
    }

    func testCopiesFromATextViewAreProtectedToo() {
        pasteboard.clearContents()
        pasteboard.setString("decrypted line", forType: .string)

        clipboard.protectCurrentContents()
        pending.removeFirst().work()

        XCTAssertTrue(pasteboard.contents.isEmpty)
    }
}

final class FakePasteboard: PasteboardWriting {
    private(set) var changeCount = 0
    private(set) var contents: [NSPasteboard.PasteboardType: String] = [:]

    func clearContents() -> Int {
        contents = [:]
        changeCount += 1
        return changeCount
    }

    func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool {
        contents[dataType] = string
        return true
    }
}
