import EncryptionCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Contacts: people to encrypt files for. Swipe to remove, + to add from a pasted key.
struct PhoneContactsView: View {
    @ObservedObject var contacts: ContactsModel
    @State private var isAdding = false
    @State private var renaming: Contact?
    @State private var newName = ""
    @State private var isRestoring = false
    @State private var backupMessage: String?

    var body: some View {
        List {
            if contacts.contacts.isEmpty {
                Text("No contacts yet. Ask someone for their ProEncrypter key and add it here.")
                    .foregroundStyle(.secondary)
            }
            ForEach(contacts.contacts) { contact in
                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.name)
                    Text(contact.fingerprint)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .swipeActions {
                    Button(role: .destructive) { contacts.remove(contact) } label: { Label("Remove", systemImage: "trash") }
                    Button { beginRename(contact) } label: { Label("Rename", systemImage: "pencil") }
                        .tint(.indigo)
                }
                .contextMenu {
                    Button { beginRename(contact) } label: { Label("Rename", systemImage: "pencil") }
                }
            }
            Section {
                Button { backUp() } label: { Label("Back Up Contacts", systemImage: "square.and.arrow.up") }
                    .disabled(contacts.contacts.isEmpty)
                Button { isRestoring = true } label: { Label("Restore Contacts", systemImage: "square.and.arrow.down") }
            } footer: {
                Text(backupMessage ?? String(localized: "A backup is a text file with each contact's key and name. Restoring adds the contacts that are not saved yet."))
            }
        }
        .alert("Rename Contact", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") { renaming.map { contacts.rename($0, to: newName) } }
            Button("Cancel", role: .cancel) {}
        }
        .fileImporter(isPresented: $isRestoring, allowedContentTypes: [.plainText, .text]) { result in
            restore(result)
        }
        .navigationTitle("Contacts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { isAdding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add Contact")
            }
        }
        .sheet(isPresented: $isAdding) {
            PhoneAddContactView(contacts: contacts)
        }
    }

    private func beginRename(_ contact: Contact) {
        newName = contact.name
        renaming = contact
    }

    /// Written to a temporary file and handed to the share sheet (Save to Files, AirDrop…).
    private func backUp() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(ContactsModel.backupFileName)
        do {
            try Data(contacts.backupText().utf8).write(to: url, options: .atomic)
            ShareSheet.present([url])
        } catch {
            backupMessage = error.localizedDescription
        }
    }

    private func restore(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            // Files from other apps' folders need their security scope opened.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let text = try String(contentsOf: url, encoding: .utf8)
            backupMessage = ContactsModel.summary(of: try contacts.restore(fromBackup: text))
        } catch {
            backupMessage = error.localizedDescription
        }
    }
}

/// Name plus a pasted key; the fingerprint shows as soon as the key is valid.
private struct PhoneAddContactView: View {
    @ObservedObject var contacts: ContactsModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var keyText = ""
    @State private var problem: String?
    @State private var isScanning = false
    @State private var photo: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                }
                Section {
                    TextField("Key (pxkey1:…)", text: $keyText, axis: .vertical)
                        .font(.system(.footnote, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        keyText = UIPasteboard.general.string ?? keyText
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                    }
                    if PhoneKeyScanner.isAvailable {
                        Button { isScanning = true } label: {
                            Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                        }
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label("QR Code from Photo", systemImage: "photo")
                    }
                    if let fingerprint = ContactsModel.fingerprint(of: keyText) {
                        LabeledContent("Fingerprint", value: fingerprint)
                            .font(.system(.footnote, design: .monospaced))
                    }
                } footer: {
                    Text("Ask the person for their key and compare the fingerprint with theirs.")
                }
                if let problem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add Contact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }
                        .disabled(name.isEmpty || keyText.isEmpty)
                }
            }
            .onChange(of: keyText) { _ in problem = nil }
            .onChange(of: photo) { item in readKey(from: item) }
            .sheet(isPresented: $isScanning) {
                NavigationStack {
                    PhoneKeyScanner { key in
                        keyText = key
                        isScanning = false
                    }
                    .ignoresSafeArea()
                    .navigationTitle("Scan QR Code")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { isScanning = false }
                        }
                    }
                }
            }
        }
    }

    /// A screenshot or photo of someone's My Key code.
    private func readKey(from item: PhotosPickerItem?) {
        guard let item else { return }
        photo = nil
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            if let key = data.flatMap(KeyQRCode.keyText(inImageData:)) {
                keyText = key
            } else {
                problem = String(localized: "No ProEncrypter key code was found in this image.")
            }
        }
    }

    private func add() {
        do {
            try contacts.add(name: name, keyText: keyText)
            dismiss()
        } catch {
            problem = error.localizedDescription
        }
    }
}
