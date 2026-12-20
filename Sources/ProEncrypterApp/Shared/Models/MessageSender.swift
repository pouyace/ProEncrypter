import EncryptionCore
import Foundation

/// Who sent a file or message that opened with My Key. Only made after it opened: the sender's
/// private key is part of the file key, so the name cannot be forged by someone else.
struct MessageSender: Equatable {
    /// The contact with this key, or `nil` for a key not in Contacts.
    let contactName: String?
    let fingerprint: String

    init(card: PublicKeyCard, contactName: String?) {
        self.contactName = contactName
        fingerprint = card.fingerprint
    }

    var isKnown: Bool { contactName != nil }

    /// "From Sara", or "From an unknown sender" (the fingerprint is shown beside it).
    var title: String {
        // Appended, not interpolated, so the name carries no invisible bidi marks.
        contactName.map { String(localized: "From") + " " + $0 } ?? String(localized: "From an unknown sender")
    }

    var systemImage: String { isKnown ? "person.crop.circle.badge.checkmark" : "person.crop.circle.badge.questionmark" }
}
