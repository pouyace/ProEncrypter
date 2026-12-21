import SwiftUI

/// "Encrypt for" with several people: a menu of contacts to tick, or back to the password.
/// Each ticked person gets their own copy (of every file, or of the message).
struct RecipientsMenu: View {
    @Binding var selection: [Contact]
    let contacts: [Contact]

    private var title: String {
        switch selection.count {
        case 0: return String(localized: "Password")
        case 1: return selection[0].name
        // Not a list of names: it would not fit, and the count reads better.
        default: return String(localized: "\(selection.count) people")
        }
    }

    var body: some View {
        LabeledContent("Encrypt for") {
            Menu(title) {
                Button {
                    selection = []
                } label: {
                    if selection.isEmpty { Label("Password", systemImage: "checkmark") } else { Text("Password") }
                }
                Divider()
                ForEach(contacts) { contact in
                    Button {
                        selection.toggle(contact)
                    } label: {
                        if selection.contains(where: { $0.id == contact.id }) {
                            Label(contact.name, systemImage: "checkmark")
                        } else {
                            Text(contact.name)
                        }
                    }
                }
            }
            .fixedSize()
        }
    }
}

extension Array where Element == Contact {
    /// Adds `contact`, or removes it if it is already chosen.
    mutating func toggle(_ contact: Contact) {
        if let index = firstIndex(where: { $0.id == contact.id }) {
            remove(at: index)
        } else {
            append(contact)
        }
    }
}
