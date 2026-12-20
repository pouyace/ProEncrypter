import EncryptionCore
import Foundation

/// The people the user can encrypt files for, sorted by name.
@MainActor
final class ContactsModel: ObservableObject {
    enum AddError: LocalizedError, Equatable {
        case emptyName
        case alreadyAdded(name: String)
        case ownKey

        var errorDescription: String? {
            switch self {
            case .emptyName: return String(localized: "Give the contact a name.")
            case .alreadyAdded(let name): return String(localized: "This key is already saved as “\(name)”.")
            case .ownKey: return String(localized: "This is your own key.")
            }
        }
    }

    @Published private(set) var contacts: [Contact]
    private let store: ContactStore
    /// The user's own key, so it is not added as a contact by mistake.
    private let ownCard: @MainActor () -> PublicKeyCard?

    init(store: ContactStore = ContactStore(), ownCard: @escaping @MainActor () -> PublicKeyCard? = { nil }) {
        self.store = store
        self.ownCard = ownCard
        contacts = store.load()
    }

    /// Adds `name` with the key found in `keyText` (a whole pasted message works).
    @discardableResult
    /// The contact's name for a sender's key, if it is in Contacts.
    func name(of card: PublicKeyCard) -> String? {
        contacts.first { $0.card == card }?.name
    }

    func add(name: String, keyText: String) throws -> Contact {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw AddError.emptyName }
        let card = try PublicKeyCard(text: keyText)
        guard card != ownCard() else { throw AddError.ownKey }
        if let existing = contacts.first(where: { $0.card == card }) {
            throw AddError.alreadyAdded(name: existing.name)
        }
        let contact = Contact(id: UUID(), name: name, keyText: card.text)
        contacts.append(contact)
        persist()
        return contact
    }

    func rename(_ contact: Contact, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[index].name = name
        persist()
    }

    func remove(_ contact: Contact) {
        contacts.removeAll { $0.id == contact.id }
        persist()
    }

    /// Fingerprint of a key being added, shown before saving so it can be compared.
    static func fingerprint(of keyText: String) -> String? {
        (try? PublicKeyCard(text: keyText))?.fingerprint
    }

    private func persist() {
        contacts.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        store.save(contacts)
    }
}
