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
