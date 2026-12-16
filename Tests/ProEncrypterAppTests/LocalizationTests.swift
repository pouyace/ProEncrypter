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
        // Interpolated values are wrapped in bidi isolates (U+2068…U+2069) so LTR names read
        // correctly inside RTL sentences; compare without them.
        XCTAssertEqual(Self.withoutIsolates(String(localized: "Encrypt \(name)", bundle: bundle)), "رمزگذاری 2 files")
        let english = Locale(identifier: "en_US")  // fixed digits, whatever the CI machine's locale
        XCTAssertEqual(Self.withoutIsolates(String(localized: "\(3) files", bundle: bundle, locale: english)), "3 فایل", "Int maps to %lld")
        XCTAssertEqual(Self.withoutIsolates(String(localized: "Finished with \(3) errors", bundle: bundle, locale: english)), "پایان با 3 خطا")
        XCTAssertEqual(String(localized: "list.separator", defaultValue: ", ", bundle: bundle), "، ")
    }

    /// Every fixed label on the iPhone screens (`Text("…")`, `Button("…")`, …) has a Persian entry,
    /// so a new screen cannot ship half in English. Interpolated keys are checked by hand.
    func testEveryIPhoneLabelHasAPersianTranslation() throws {
        let persian = try table("fa")
        let iOSFolder = Self.localizationFolder.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("iOS")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: iOSFolder, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 10, "The iPhone sources were not found")

        let label = try NSRegularExpression(
            pattern: #"\b(?:Text|Label|Button|Section|navigationTitle|SecureField|Toggle|Picker|alert|LocalizedStringKey)\(\s*"((?:[^"\\]|\\.)*)""#
        )
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in label.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                let key = String(source[range])
                guard !key.contains("\\(") else { continue }
                XCTAssertNotNil(persian[key], "No Persian for \"\(key)\" in \(file.lastPathComponent)")
            }
        }
    }

    /// iOS shows the Face ID prompt from Info.plist, so it is translated in `InfoPlist.strings`.
    func testIPhoneFaceIDPromptIsTranslated() throws {
        let folder = Self.localizationFolder.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("iOS/Localization")
        for language in ["en", "fa"] {
            let url = folder.appendingPathComponent("\(language).lproj/InfoPlist.strings")
            let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], "\(language) InfoPlist.strings must parse")
            XCTAssertFalse(table["NSFaceIDUsageDescription", default: ""].isEmpty, language)
        }
    }

    func testTranslationsAreFoundOnlyWhereTheTablesWereCopied() throws {
        XCTAssertTrue(LanguageStore.hasTranslations(for: .persian, in: try makeBundle(languages: ["fa"])))
        XCTAssertFalse(LanguageStore.hasTranslations(for: .persian, in: try makeBundle(languages: [])), "Like a bare swift run binary")
        XCTAssertTrue(LanguageStore.hasTranslations(for: .english, in: try makeBundle(languages: [])), "English is the source text")
    }

    func testLanguageStoreWritesAndClearsTheOverride() throws {
        let suite = "LanguageStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        /// Reads only this app's domain; `object(forKey:)` would fall through to the global one.
        func override() -> Any? { defaults.persistentDomain(forName: suite)?[LanguageStore.appleLanguagesKey] }
        let store = LanguageStore(defaults: defaults)
        XCTAssertEqual(store.selection, .system)

        store.select(.persian)
        XCTAssertEqual(store.selection, .persian)
        XCTAssertEqual(override() as? [String], ["fa"])

        store.select(.system)
        XCTAssertEqual(store.selection, .system)
        XCTAssertNil(override(), "System removes the per-app override")
    }

    // MARK: - Helpers

    private static func withoutIsolates(_ string: String) -> String {
        string.filter { $0 != "\u{2068}" && $0 != "\u{2069}" }
    }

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
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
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
