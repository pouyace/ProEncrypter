import XCTest
@testable import ProEncrypterApp

/// The iPhone Home Screen quick actions: the inbox hands each one out once, and every action is
/// declared in the Xcode project and translated into Persian.
@MainActor
final class QuickActionTests: XCTestCase {
    private static let iOSFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // ProEncrypterAppTests
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // repository root
        .appendingPathComponent("iOS")

    func testInboxHandsTheActionOutOnce() {
        let inbox = QuickActionInbox()
        XCTAssertNil(inbox.take())
        XCTAssertTrue(inbox.deliver(type: QuickAction.encryptText.type))
        XCTAssertEqual(inbox.pending, .encryptText)
        XCTAssertEqual(inbox.take(), .encryptText)
        XCTAssertNil(inbox.take())
        XCTAssertNil(inbox.pending)
    }

    func testTheLatestActionWins() {
        let inbox = QuickActionInbox()
        inbox.deliver(type: QuickAction.encryptText.type)
        inbox.deliver(type: QuickAction.encryptPhotos.type)
        XCTAssertEqual(inbox.take(), .encryptPhotos)
    }

    func testUnknownTypesAreReportedUnhandled() {
        let inbox = QuickActionInbox()
        XCTAssertFalse(inbox.deliver(type: "app.proencrypter.ios.removed-action"))
        XCTAssertNil(inbox.pending)
    }

    func testEveryActionIsDeclaredInTheProject() throws {
        let project = try String(contentsOf: Self.iOSFolder.appendingPathComponent("project.yml"), encoding: .utf8)
        for action in QuickAction.allCases {
            XCTAssertTrue(project.contains("UIApplicationShortcutItemType: \(action.type)"), action.type)
            XCTAssertTrue(project.contains("UIApplicationShortcutItemTitle: \(action.title)"), action.title)
        }
        XCTAssertEqual(project.components(separatedBy: "UIApplicationShortcutItemType:").count - 1, QuickAction.allCases.count)
    }

    func testEveryActionTitleIsTranslated() throws {
        for language in ["en", "fa"] {
            let url = Self.iOSFolder.appendingPathComponent("Localization/\(language).lproj/InfoPlist.strings")
            let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], language)
            for action in QuickAction.allCases {
                XCTAssertFalse(table[action.title, default: ""].isEmpty, "\(language): \(action.title)")
            }
        }
    }
}
