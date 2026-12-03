import AppKit
import XCTest
@testable import ProEncrypterApp

final class ServicesProviderTests: XCTestCase {
    private var files: FileOpenQueue!
    private var texts: DeliveryQueue<String>!
    private var provider: ServicesProvider!
    private var pasteboard: NSPasteboard!

    override func setUp() {
        files = FileOpenQueue()
        texts = DeliveryQueue<String>()
        provider = ServicesProvider(files: files, texts: texts)
        pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
    }

    func testSelectedFinderFilesJoinTheQueue() {
        let urls = [URL(fileURLWithPath: "/tmp/photo.jpg"), URL(fileURLWithPath: "/tmp/secret.pxenc")]
        pasteboard.writeObjects(urls as [NSURL])
        var received: [URL] = []
        files.attach { received += $0 }

        XCTAssertNil(provider.receiveFiles(from: pasteboard))
        XCTAssertEqual(received, urls)
    }

    func testSelectedTextReachesTheTextSheet() {
        pasteboard.setString("meet at nine", forType: .string)
        var received: [String] = []
        texts.attach { received += $0 }

        XCTAssertNil(provider.receiveText(from: pasteboard))
        XCTAssertEqual(received, ["meet at nine"])
    }

    func testEmptyRequestsReportAnError() {
        pasteboard.setString("   \n", forType: .string)
        XCTAssertEqual(provider.receiveText(from: pasteboard), "No text was selected.")
        XCTAssertEqual(provider.receiveFiles(from: pasteboard), "No files were selected.")
    }
}

/// Info.plist and the code must agree on selector names, and every title must be translated.
final class ServicesDeclarationTests: XCTestCase {
    private static let resources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources")

    private func declaredServices() throws -> [[String: Any]] {
        let data = try Data(contentsOf: Self.resources.appendingPathComponent("Info.plist"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        return try XCTUnwrap(plist["NSServices"] as? [[String: Any]])
    }

    func testEveryDeclaredMessageIsImplemented() throws {
        for service in try declaredServices() {
            let message = try XCTUnwrap(service["NSMessage"] as? String)
            XCTAssertTrue(
                ServicesProvider.instancesRespond(to: NSSelectorFromString("\(message):userData:error:")),
                "ServicesProvider has no handler for \(message)"
            )
        }
    }

    func testEveryMenuTitleHasAPersianTranslation() throws {
        let url = Self.resources.appendingPathComponent("Localization/fa.lproj/ServicesMenu.strings")
        let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
        for service in try declaredServices() {
            let title = try XCTUnwrap((service["NSMenuItem"] as? [String: String])?["default"])
            XCTAssertNotNil(table[title], "Missing translation for \"\(title)\"")
        }
    }
}

@MainActor
final class TextServiceTests: XCTestCase {
    func testReceivedTextOpensTheSheetWithoutRunning() {
        let model = TextEncryptionModel(preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())))
        model.password = "typed earlier"

        model.receive("hello")

        XCTAssertTrue(model.isPresented)
        XCTAssertEqual(model.input, "hello")
        XCTAssertEqual(model.password, "typed earlier")
        XCTAssertNil(model.result, "Nothing is encrypted until the user asks")
    }
}
