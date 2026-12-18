import Foundation

/// A Home Screen quick action of the iPhone app (touch and hold the icon).
///
/// The actions are declared in `iOS/project.yml` (Info.plist `UIApplicationShortcutItems`) with
/// these `type` strings and titles; the titles are translated in `iOS/Localization/*/InfoPlist.strings`.
/// Kept platform-neutral so the mapping is unit tested on the Mac.
enum QuickAction: String, CaseIterable {
    case encryptPhotos = "app.proencrypter.ios.encrypt-photos"
    case encryptText = "app.proencrypter.ios.encrypt-text"

    /// The `UIApplicationShortcutItemType`; unknown types (from an older build) are ignored.
    init?(type: String) {
        self.init(rawValue: type)
    }

    var type: String { rawValue }

    /// The English title, also the `InfoPlist.strings` key iOS translates it with.
    var title: String {
        switch self {
        case .encryptPhotos: return "Encrypt Photos"
        case .encryptText: return "Encrypt Text"
        }
    }
}

/// Holds the quick action the user chose until the interface is ready to act on it.
///
/// A cold launch delivers the action before any view exists, so it waits here; the root view
/// takes it once on appearance and again whenever a new one arrives.
@MainActor
final class QuickActionInbox: ObservableObject {
    @Published private(set) var pending: QuickAction?

    /// Returns false for a type this build does not know, so iOS can report it unhandled.
    @discardableResult
    func deliver(type: String) -> Bool {
        guard let action = QuickAction(type: type) else { return false }
        pending = action
        return true
    }

    /// Hands the pending action out exactly once.
    func take() -> QuickAction? {
        defer { pending = nil }
        return pending
    }
}
