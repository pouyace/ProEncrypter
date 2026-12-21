import EncryptionCore
import Foundation

/// Who sent a file or message that opened with My Key. Only made after it opened: the sender's
/// private key is part of the file key, so the name cannot be forged by someone else.
struct MessageSender: Equatable {
    /// The contact with this key, or `nil` for a key not in Contacts.
    let contactName: String?
    let fingerprint: String
    /// The sender's key line, so an unknown sender can be added to Contacts in one step.
    let keyText: String

    init(card: PublicKeyCard, contactName: String?) {
        self.contactName = contactName
        fingerprint = card.fingerprint
        keyText = card.text
    }

    /// The same sender, named again from Contacts (after one is added or renamed).
    func renamed(using contactName: (PublicKeyCard) -> String?) -> MessageSender {
        guard let card = try? PublicKeyCard(text: keyText) else { return self }
        return MessageSender(card: card, contactName: contactName(card))
    }

    var isKnown: Bool { contactName != nil }

    /// "From Sara", or "From an unknown sender" (the fingerprint is shown beside it).
    var title: String {
        // Appended, not interpolated, so the name carries no invisible bidi marks.
        contactName.map { String(localized: "From") + " " + $0 } ?? String(localized: "From an unknown sender")
    }

    var systemImage: String { isKnown ? "person.crop.circle.badge.checkmark" : "person.crop.circle.badge.questionmark" }
}
