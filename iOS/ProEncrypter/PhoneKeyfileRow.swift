import EncryptionCore
import SwiftUI

/// The optional second secret: choose any file as keyfile, or create a random one.
///
/// A new keyfile is written to the app's Documents folder and the share sheet opens right away,
/// so it can be saved somewhere else too: without it, the files it protects cannot be opened.
struct PhoneKeyfileRow: View {
    @ObservedObject var viewModel: EncryptionViewModel
    /// Opens the Files screen's picker; a picker inside a list row is unreliable on iOS 16.
    let chooseKeyfile: () -> Void

    var body: some View {
        Group {
            if let keyfile = viewModel.keyfile {
                HStack {
                    Label(keyfile.name, systemImage: "key.horizontal.fill")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Remove", role: .destructive) { viewModel.clearKeyfile() }
                        .buttonStyle(.borderless)
                }
            } else {
                Menu {
                    Button(action: chooseKeyfile) {
                        Label("Choose Keyfile…", systemImage: "folder")
                    }
                    Button(action: createKeyfile) {
                        Label("Create New Keyfile", systemImage: "key.horizontal")
                    }
                } label: {
                    Label("Add Keyfile (Optional)", systemImage: "key.horizontal")
                }
            }
            if let error = viewModel.keyfileError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if !viewModel.itemsNeedingKeyfile.isEmpty {
                Label("Some files need a keyfile — choose it to open them.", systemImage: "key.horizontal.fill")
                    .font(.footnote)
                    .foregroundStyle(.purple)
            }
        }
    }

    private func createKeyfile() {
        let url = UniqueFileNamer.availableURL(in: PhoneFolders.documents, preferredName: "ProEncrypter.key")
        viewModel.createKeyfile(at: url)
        if viewModel.keyfile?.url == url { ShareSheet.present([url]) }
    }
}
