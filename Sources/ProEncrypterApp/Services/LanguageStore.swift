import AppKit
import Foundation

/// The interface language the user picked in Settings.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case persian = "fa"

    var id: String { rawValue }

    /// Each language is named in itself, so it can be found even when the UI is unreadable.
    var title: String {
        switch self {
        case .system: return String(localized: "System")
        case .english: return "English"
        case .persian: return "فارسی"
        }
    }
}

/// Persists the language choice as this app's `AppleLanguages` override.
///
/// macOS reads `AppleLanguages` when the app launches, so a change applies after a restart.
/// "System" removes the override and the app follows the system language again.
struct LanguageStore {
    static let appleLanguagesKey = "AppleLanguages"
    private static let selectionKey = "interfaceLanguage"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Whether the running app has a string table for `language`. The tables are copied into
    /// the `.app` by `scripts/build-app.sh`; a bare `swift run` binary has none, so a choice
    /// there is saved but cannot change what is shown.
    static func hasTranslations(for language: AppLanguage, in bundle: Bundle = .main) -> Bool {
        language == .system || language == .english
            || bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language.rawValue) != nil
    }

    var selection: AppLanguage {
        defaults.string(forKey: Self.selectionKey).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    func select(_ language: AppLanguage) {
        if language == .system {
            defaults.removeObject(forKey: Self.selectionKey)
            defaults.removeObject(forKey: Self.appleLanguagesKey)
        } else {
            defaults.set(language.rawValue, forKey: Self.selectionKey)
            defaults.set([language.rawValue], forKey: Self.appleLanguagesKey)
        }
    }
}

/// Starts a fresh copy of the app, then quits this one.
enum AppRelauncher {
    /// Only a packaged `.app` can be relaunched; `swift run` has no bundle to open.
    static var isAvailable: Bool { Bundle.main.bundleIdentifier != nil }

    @MainActor
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
