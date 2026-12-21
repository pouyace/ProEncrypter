import SwiftUI

/// "Encrypt for": the password, or one of the contacts. Used for files and messages, Mac and iPhone.
struct RecipientPicker: View {
    @Binding var selection: Contact?
    let contacts: [Contact]

    var body: some View {
        Picker("Encrypt for", selection: $selection) {
            Text("Password").tag(Contact?.none)
            ForEach(contacts) { contact in
                Text(contact.name).tag(Contact?.some(contact))
            }
        }
    }
}

/// "Encrypt for" with several people: a menu of contacts to tick, or back to the password.
/// Each ticked person gets their own copy of every file.
struct RecipientsMenu: View {
    @ObservedObject var viewModel: EncryptionViewModel
    let contacts: [Contact]

    private var title: String {
        switch viewModel.recipients.count {
        case 0: return String(localized: "Password")
        case 1: return viewModel.recipients[0].name
        // Not interpolated as a list of names: it would not fit, and the count reads better.
        default: return String(localized: "\(viewModel.recipients.count) people")
        }
    }

    var body: some View {
        LabeledContent("Encrypt for") {
            Menu(title) {
                Button {
                    viewModel.recipients = []
                } label: {
                    if viewModel.recipients.isEmpty { Label("Password", systemImage: "checkmark") } else { Text("Password") }
                }
                Divider()
                ForEach(contacts) { contact in
                    Button {
                        viewModel.toggleRecipient(contact)
                    } label: {
                        if viewModel.recipients.contains(where: { $0.id == contact.id }) {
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
