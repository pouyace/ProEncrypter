import Foundation

extension FileItem {
    /// What VoiceOver reads for a row, e.g. "photo.jpg, will be encrypted, 2 MB, waiting".
    /// Everything the badges and icons show visually is spelled out here.
    var accessibilitySummary: String {
        var parts = [
            name,
            operation == .encrypt ? String(localized: "will be encrypted") : String(localized: "will be decrypted"),
            formattedSize
        ]
        if let securityLevel {
            parts.append(String(localized: "\(securityLevel.title) security"))
        }
        if let sender {
            parts.append(sender.title)
        }
        if hasRememberedPassword {
            parts.append(String(localized: "password saved in Keychain"))
        }
        if requiresKeyfile {
            parts.append(String(localized: "needs a keyfile"))
            if let keyfileName = openingKeyfileName {
                parts.append(String(localized: "opens with") + " " + keyfileName)
            }
        }
        parts.append(status.accessibilityDescription)
        return parts.joined(separator: String(localized: "list.separator", defaultValue: ", "))
    }
}

extension FileItem.Status {
    var accessibilityDescription: String {
        switch self {
        case .pending: return String(localized: "waiting")
        case .processing(let progress): return String(localized: "\(Int(progress * 100)) percent done")
        case .completed: return String(localized: "done")
        case .failed(let message): return String(localized: "failed: \(message)")
        case .cancelled: return String(localized: "cancelled")
        }
    }
}
