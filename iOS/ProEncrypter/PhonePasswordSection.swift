import SwiftUI

/// The Files screen's password section: the shared fields plus the keyfile row.
struct PhonePasswordSection: View {
    @ObservedObject var viewModel: EncryptionViewModel
    let chooseKeyfile: () -> Void
    @EnvironmentObject private var contacts: ContactsModel

    var body: some View {
        Section {
            if !contacts.contacts.isEmpty {
                RecipientsMenu(selection: $viewModel.recipients, contacts: contacts.contacts)
            }
            PhonePasswordFields(viewModel: viewModel)
            PhoneKeyfileRow(viewModel: viewModel, chooseKeyfile: chooseKeyfile)
        } header: {
            Text("Password")
        } footer: {
            Text("There is no way to recover a file if its password is lost.")
        }
    }
}
