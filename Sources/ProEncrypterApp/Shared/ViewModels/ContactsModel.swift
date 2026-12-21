import EncryptionCore
import Foundation

/// The people the user can encrypt files for, sorted by name.
@MainActor
final class ContactsModel: ObservableObject {
    enum AddError: LocalizedError, Equatable {
        case emptyName
        case alreadyAdded(name: String)
        case ownKey
        case noContactsInFile

        var errorDescription: String? {
            switch self {
            case .noContactsInFile: return String(localized: "No contacts were found in this file.")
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

    /// The contact's name for a sender's key, if it is in Contacts.
    func name(of card: PublicKeyCard) -> String? {
        contacts.first { $0.card == card }?.name
    }

    /// Adds `name` with the key found in `keyText` (a whole pasted message works).
    @discardableResult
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

    // MARK: - Backup

    /// What an import did: new contacts, and lines left out (already saved, own key, unreadable).
    struct ImportResult: Equatable {
        var added = 0
        var skipped = 0
    }

    static let backupHeader = "ProEncrypter contacts v1"
    static let backupFileName = "ProEncrypter Contacts.txt"

    /// One contact per line, key first: readable, and each line also works when pasted into
    /// "Add Contact". Public keys are not secret; the names are, a little — the file can itself
    /// be encrypted with ProEncrypter before it is stored somewhere shared.
    func backupText() -> String {
        ([Self.backupHeader] + contacts.map { $0.keyText + " " + $0.name }).joined(separator: "\n") + "\n"
    }

    /// Adds every contact in a backup. Keys already saved keep their current name, so restoring
    /// an old backup never undoes a rename.
    @discardableResult
    func restore(fromBackup text: String) throws -> ImportResult {
        var result = ImportResult()
        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix(PublicKeyCard.prefix) else { continue }
            let parts = line.split(separator: " ", maxSplits: 1)
            let name = parts.count == 2 ? String(parts[1]) : ""
            do {
                try add(name: name, keyText: String(parts[0]))
                result.added += 1
            } catch {
                result.skipped += 1
            }
        }
        guard result.added + result.skipped > 0 else { throw AddError.noContactsInFile }
        return result
    }

    /// "Added 3 contacts, 1 already saved or unreadable" for the restore message.
    static func summary(of result: ImportResult) -> String {
        var text = String(localized: "Added \(result.added) contacts")
        if result.skipped > 0 { text += String(localized: ", \(result.skipped) already saved or unreadable") }
        return text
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
