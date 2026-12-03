import EncryptionCore
import Foundation

/// User choices that persist between launches. The password itself is never stored here;
/// at most it goes to the Keychain, per file, when `remembersPasswords` is on.
struct Preferences: Equatable {
    var outputDirectory: URL?
    var hidesFileNames = false
    var removesOriginals = false
    /// Encrypt all selected files into a single archive instead of one file each.
    var combinesIntoArchive = false
    var securityLevel: SecurityLevel = .standard
    /// Save the password of each newly encrypted file in the Keychain.
    var remembersPasswords = false
}

/// Loads and saves `Preferences` in `UserDefaults`.
struct PreferencesStore {
    private enum Key {
        static let outputDirectory = "outputDirectoryPath"
        static let hidesFileNames = "hidesFileNames"
        static let removesOriginals = "removesOriginals"
        static let combinesIntoArchive = "combinesIntoArchive"
        static let securityLevel = "securityLevel"
        static let remembersPasswords = "remembersPasswords"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> Preferences {
        Preferences(
            outputDirectory: existingDirectory(atPath: defaults.string(forKey: Key.outputDirectory)),
            hidesFileNames: defaults.bool(forKey: Key.hidesFileNames),
            removesOriginals: defaults.bool(forKey: Key.removesOriginals),
            combinesIntoArchive: defaults.bool(forKey: Key.combinesIntoArchive),
            securityLevel: defaults.string(forKey: Key.securityLevel).flatMap(SecurityLevel.init) ?? .standard,
            remembersPasswords: defaults.bool(forKey: Key.remembersPasswords)
        )
    }

    func save(_ preferences: Preferences) {
        defaults.set(preferences.outputDirectory?.path, forKey: Key.outputDirectory)
        defaults.set(preferences.hidesFileNames, forKey: Key.hidesFileNames)
        defaults.set(preferences.removesOriginals, forKey: Key.removesOriginals)
        defaults.set(preferences.combinesIntoArchive, forKey: Key.combinesIntoArchive)
        defaults.set(preferences.securityLevel.rawValue, forKey: Key.securityLevel)
        defaults.set(preferences.remembersPasswords, forKey: Key.remembersPasswords)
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
        didSet { store.save(preferences) }
    }

    private let store: PreferencesStore

    init(store: PreferencesStore = PreferencesStore()) {
        self.store = store
        self.preferences = store.load()
    }
}
