import EncryptionCore
import XCTest
@testable import ProEncrypterApp

/// Guards the string tables: they must parse, keep every format placeholder, and actually be
/// found by the same `String(localized:)` keys the code produces.
final class LocalizationTests: XCTestCase {
    private static let localizationFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // ProEncrypterAppTests
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // repository root
        .appendingPathComponent("Resources/Localization")

    private func table(_ language: String) throws -> [String: String] {
        let url = Self.localizationFolder.appendingPathComponent("\(language).lproj/Localizable.strings")
        let dictionary = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], "\(language) table must parse")
        return dictionary
    }

    func testTablesParse() throws {
        XCTAssertFalse(try table("en").isEmpty)
        XCTAssertGreaterThan(try table("fa").count, 80)
    }

    func testPersianKeepsEveryPlaceholder() throws {
        for (key, value) in try table("fa") where key != "list.separator" {
            XCTAssertFalse(value.isEmpty, "Empty translation for \"\(key)\"")
            XCTAssertEqual(Self.placeholders(in: value), Self.placeholders(in: key), "Placeholders differ for \"\(key)\"")
        }
    }

    func testCodeKeysResolveInPersian() throws {
        let bundle = try makeBundle(languages: ["fa"])
        let name = "2 files"
        XCTAssertEqual(String(localized: "Encrypt \(name)", bundle: bundle), "رمزگذاری 2 files")
        let english = Locale(identifier: "en_US")  // fixed digits, whatever the CI machine's locale
        XCTAssertEqual(String(localized: "\(3) files", bundle: bundle, locale: english), "3 فایل", "Int maps to %lld")
        XCTAssertEqual(String(localized: "Finished with \(3) errors", bundle: bundle, locale: english), "پایان با 3 خطا")
        XCTAssertEqual(String(localized: "list.separator", defaultValue: ", ", bundle: bundle), "، ")
    }

    func testLanguageStoreWritesAndClearsTheOverride() {
        let defaults = UserDefaults.ephemeral()
        let store = LanguageStore(defaults: defaults)
        XCTAssertEqual(store.selection, .system)

        store.select(.persian)
        XCTAssertEqual(store.selection, .persian)
        XCTAssertEqual(defaults.stringArray(forKey: LanguageStore.appleLanguagesKey), ["fa"])

        store.select(.system)
        XCTAssertEqual(store.selection, .system)
        XCTAssertNil(defaults.object(forKey: LanguageStore.appleLanguagesKey))
    }

    // MARK: - Helpers

    private static func placeholders(in string: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@)")
        let range = NSRange(string.startIndex..., in: string)
        return regex.matches(in: string, range: range).compactMap {
            Range($0.range, in: string).map { String(string[$0]) }
        }
    }

    /// A throw-away bundle containing only the requested `.lproj` tables.
    private func makeBundle(languages: [String]) throws -> Bundle {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalizationTests-\(UUID().uuidString).bundle")
        for language in languages {
            let folder = root.appendingPathComponent("\(language).lproj")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(
                at: Self.localizationFolder.appendingPathComponent("\(language).lproj/Localizable.strings"),
                to: folder.appendingPathComponent("Localizable.strings")
            )
        }
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return try XCTUnwrap(Bundle(url: root))
    }
}
