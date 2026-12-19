import EncryptionCore
import Foundation

/// User choices that persist between launches. The password itself is never stored here;
/// at most it goes to the Keychain, per file, when `remembersPasswords` is on.
struct Preferences: Equatable {
    var outputDirectory: URL?
    var hidesFileNames = false
    /// Pad encrypted files so their length does not reveal the exact original size.
    var hidesFileSizes = false
    var removesOriginals = false
    /// Encrypt all selected files into a single archive instead of one file each.
    var combinesIntoArchive = false
    var securityLevel: SecurityLevel = .standard
    /// Save the password of each newly encrypted file in the Keychain.
    var remembersPasswords = false
    /// Clear the password fields after this much idle time, and when the Mac sleeps or locks.
    var passwordAutoClear: PasswordAutoClear = .fiveMinutes
    /// Keep a bookmark to the last keyfile so it can be chosen again with one click.
    /// Only its location is stored, never its contents or digest.
    var remembersKeyfileLocation = false
    /// Delete the decrypted copies handed to other apps as soon as the preview closes, instead of
    /// when the app quits or the Mac locks. Off by default: the other app may still be editing.
    var removesOpenedCopiesOnClose = false
    /// How encrypted text is written: a marked block, or disguised as words, emoji or Persian letters.
    var blockStyle: BlockStyle = .block
}

/// When the typed password is wiped from memory if it has not been used.
enum PasswordAutoClear: Int, CaseIterable, Identifiable {
    case never = 0
    case oneMinute = 1
    case fiveMinutes = 5
    case fifteenMinutes = 15

    var id: Int { rawValue }

    /// Idle time before clearing; `nil` keeps the password until the app quits.
    var timeout: TimeInterval? {
        self == .never ? nil : TimeInterval(rawValue * 60)
    }

    var title: String {
        self == .never ? String(localized: "Never") : String(localized: "After \(rawValue) min")
    }
}

/// Loads and saves `Preferences` in `UserDefaults`.
struct PreferencesStore {
    private enum Key {
        static let outputDirectory = "outputDirectoryPath"
        static let hidesFileNames = "hidesFileNames"
        static let hidesFileSizes = "hidesFileSizes"
        static let removesOriginals = "removesOriginals"
        static let combinesIntoArchive = "combinesIntoArchive"
        static let securityLevel = "securityLevel"
        static let remembersPasswords = "remembersPasswords"
        static let passwordAutoClear = "passwordAutoClearMinutes"
        static let remembersKeyfileLocation = "remembersKeyfileLocation"
        static let removesOpenedCopiesOnClose = "removesOpenedCopiesOnClose"
        static let blockStyle = "textBlockStyle"
        static let keyfileBookmark = "lastKeyfileBookmark"
        static let keyfileName = "lastKeyfileName"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> Preferences {
        Preferences(
            outputDirectory: existingDirectory(atPath: defaults.string(forKey: Key.outputDirectory)),
            hidesFileNames: defaults.bool(forKey: Key.hidesFileNames),
            hidesFileSizes: defaults.bool(forKey: Key.hidesFileSizes),
            removesOriginals: defaults.bool(forKey: Key.removesOriginals),
            combinesIntoArchive: defaults.bool(forKey: Key.combinesIntoArchive),
            securityLevel: defaults.string(forKey: Key.securityLevel).flatMap(SecurityLevel.init) ?? .standard,
            remembersPasswords: defaults.bool(forKey: Key.remembersPasswords),
            // `integer(forKey:)` would read a missing value as 0 = never; the default is 5 minutes.
            passwordAutoClear: (defaults.object(forKey: Key.passwordAutoClear) as? Int)
                .flatMap(PasswordAutoClear.init(rawValue:)) ?? .fiveMinutes,
            remembersKeyfileLocation: defaults.bool(forKey: Key.remembersKeyfileLocation),
            removesOpenedCopiesOnClose: defaults.bool(forKey: Key.removesOpenedCopiesOnClose),
            blockStyle: defaults.string(forKey: Key.blockStyle).flatMap(BlockStyle.init(rawValue:)) ?? .block
        )
    }

    func save(_ preferences: Preferences) {
        defaults.set(preferences.outputDirectory?.path, forKey: Key.outputDirectory)
        defaults.set(preferences.hidesFileNames, forKey: Key.hidesFileNames)
        defaults.set(preferences.hidesFileSizes, forKey: Key.hidesFileSizes)
        defaults.set(preferences.removesOriginals, forKey: Key.removesOriginals)
        defaults.set(preferences.combinesIntoArchive, forKey: Key.combinesIntoArchive)
        defaults.set(preferences.securityLevel.rawValue, forKey: Key.securityLevel)
        defaults.set(preferences.remembersPasswords, forKey: Key.remembersPasswords)
        defaults.set(preferences.passwordAutoClear.rawValue, forKey: Key.passwordAutoClear)
        defaults.set(preferences.remembersKeyfileLocation, forKey: Key.remembersKeyfileLocation)
        defaults.set(preferences.removesOpenedCopiesOnClose, forKey: Key.removesOpenedCopiesOnClose)
        defaults.set(preferences.blockStyle.rawValue, forKey: Key.blockStyle)
        if !preferences.remembersKeyfileLocation { forgetKeyfileLocation() }
    }

    // MARK: - Last keyfile

    /// Stores a bookmark, which follows the file when it is moved or renamed on its volume.
    func saveKeyfileLocation(_ url: URL) {
        guard let bookmark = try? url.bookmarkData() else { return }
        defaults.set(bookmark, forKey: Key.keyfileBookmark)
        defaults.set(url.lastPathComponent, forKey: Key.keyfileName)
    }

    /// The name shown before resolving, so an unplugged drive still shows what is expected.
    func keyfileLocationName() -> String? {
        defaults.data(forKey: Key.keyfileBookmark) == nil ? nil : defaults.string(forKey: Key.keyfileName)
    }

    /// Where the keyfile is now, or `nil` if it was deleted or its drive is not connected.
    /// The bookmark is kept in the second case, so it works again once the drive is back.
    func resolveKeyfileLocation() -> URL? {
        guard let bookmark = defaults.data(forKey: Key.keyfileBookmark) else { return nil }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ), FileManager.default.fileExists(atPath: url.path) else { return nil }
        if isStale { saveKeyfileLocation(url) }
        return url
    }

    func forgetKeyfileLocation() {
        defaults.removeObject(forKey: Key.keyfileBookmark)
        defaults.removeObject(forKey: Key.keyfileName)
    }

    /// A remembered folder that was since deleted or unmounted falls back to "next to the original".
    private func existingDirectory(atPath path: String?) -> URL? {
        var isDirectory: ObjCBool = false
        guard let path, FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

/// Single source of truth for preferences, shared by the main window and the Settings window.
@MainActor
final class PreferencesModel: ObservableObject {
    @Published var preferences: Preferences {
        didSet {
            store.save(preferences)
            if !preferences.remembersKeyfileLocation { lastKeyfileName = nil }
        }
    }

    /// Name of the remembered keyfile, when that setting is on and one was used.
    @Published private(set) var lastKeyfileName: String?

    private let store: PreferencesStore

    init(store: PreferencesStore = PreferencesStore()) {
        self.store = store
        let preferences = store.load()
        self.preferences = preferences
        self.lastKeyfileName = preferences.remembersKeyfileLocation ? store.keyfileLocationName() : nil
    }

    /// Notes the keyfile just used; does nothing unless the user opted in.
    func rememberKeyfile(at url: URL) {
        guard preferences.remembersKeyfileLocation else { return }
        store.saveKeyfileLocation(url)
        lastKeyfileName = store.keyfileLocationName()
    }

    /// Resolves the remembered keyfile now, following moves and renames.
    func lastKeyfileLocation() -> URL? {
        preferences.remembersKeyfileLocation ? store.resolveKeyfileLocation() : nil
    }
}
