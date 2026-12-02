import Foundation

/// User choices that persist between launches. The password is deliberately never stored.
struct Preferences: Equatable {
    var outputDirectory: URL?
    var hidesFileNames = false
    var removesOriginals = false
}

/// Loads and saves `Preferences` in `UserDefaults`.
struct PreferencesStore {
    private enum Key {
        static let outputDirectory = "outputDirectoryPath"
        static let hidesFileNames = "hidesFileNames"
        static let removesOriginals = "removesOriginals"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> Preferences {
        Preferences(
            outputDirectory: existingDirectory(atPath: defaults.string(forKey: Key.outputDirectory)),
            hidesFileNames: defaults.bool(forKey: Key.hidesFileNames),
            removesOriginals: defaults.bool(forKey: Key.removesOriginals)
        )
    }

    func save(_ preferences: Preferences) {
        defaults.set(preferences.outputDirectory?.path, forKey: Key.outputDirectory)
        defaults.set(preferences.hidesFileNames, forKey: Key.hidesFileNames)
        defaults.set(preferences.removesOriginals, forKey: Key.removesOriginals)
    }

    /// A remembered folder that was since deleted or unmounted falls back to "next to the original".
    private func existingDirectory(atPath path: String?) -> URL? {
        var isDirectory: ObjCBool = false
        guard let path, FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}
