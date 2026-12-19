import EncryptionCore
import Foundation

extension BlockStyle: Identifiable {
    public var id: String { rawValue }

    /// The name in the style picker.
    var title: String {
        switch self {
        case .block: return String(localized: "Encrypted Block")
        case .words: return String(localized: "Words")
        case .emoji: return String(localized: "Emoji")
        case .persian: return String(localized: "Persian Letters")
        }
    }

    /// One line under the picker: what the result looks like.
    var explanation: String {
        switch self {
        case .block: return String(localized: "Marked BEGIN…END, so anyone can see it is encrypted.")
        case .words: return String(localized: "Looks like ordinary English words.")
        case .emoji: return String(localized: "Looks like a row of emoji.")
        case .persian: return String(localized: "Looks like Persian text.")
        }
    }
}
