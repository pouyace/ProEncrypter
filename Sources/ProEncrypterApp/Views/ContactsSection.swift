import AppKit
import EncryptionCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Contacts: people to encrypt files for, and a form to add one from a pasted key.
struct ContactsSection: View {
    @ObservedObject var contacts: ContactsModel
    @State private var name = ""
    @State private var keyText = ""
    @State private var problem: String?
    @State private var renaming: Contact?
    @State private var newName = ""
    @State private var backupMessage: String?

    var body: some View {
        Section {
            ForEach(contacts.contacts) { contact in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contact.name)
                        Text(contact.fingerprint)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer()
                    Button {
                        newName = contact.name
                        renaming = contact
                    } label: { Image(systemName: "pencil") }
                        .buttonStyle(.borderless)
                        .help("Rename Contact")
                        .accessibilityLabel("Rename Contact")
                    Button(role: .destructive) { contacts.remove(contact) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Remove Contact")
                        .accessibilityLabel("Remove Contact")
                }
            }

            TextField("Name", text: $name)
            HStack {
                TextField("Key (pxkey1:…)", text: $keyText)
                    .font(.system(.body, design: .monospaced))
                Button("Read QR Code…", action: readQRCode)
                    .help("Choose a photo or screenshot of the person's key code")
            }
            if let fingerprint = ContactsModel.fingerprint(of: keyText) {
                // Compared with the other person (on a call, in person) before trusting the key.
                LabeledContent("Fingerprint", value: fingerprint)
                    .font(.system(.body, design: .monospaced))
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            HStack {
                Text("Ask the person for their key and compare the fingerprint with theirs.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add Contact", action: add)
                    .disabled(name.isEmpty || keyText.isEmpty)
            }
            HStack {
                if let backupMessage {
                    Text(backupMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Back Up Contacts…", action: backUp)
                    .disabled(contacts.contacts.isEmpty)
                    .help("Save the list as a text file, to restore it later or on another Mac")
                Button("Restore Contacts…", action: restore)
                    .help("Add the contacts from a backup file; contacts already saved keep their names")
            }
        } header: {
            Label("Contacts", systemImage: "person.2")
        }
        .onChange(of: keyText) { _ in problem = nil }
        .alert("Rename Contact", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") { renaming.map { contacts.rename($0, to: newName) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func backUp() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = ContactsModel.backupFileName
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(contacts.backupText().utf8).write(to: url, options: .atomic)
            backupMessage = String(localized: "Contacts saved.")
        } catch {
            backupMessage = error.localizedDescription
        }
    }

    private func restore() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.prompt = String(localized: "Restore")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            backupMessage = ContactsModel.summary(of: try contacts.restore(fromBackup: text))
        } catch {
            backupMessage = error.localizedDescription
        }
    }

    private func readQRCode() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = String(localized: "Read QR Code")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let key = KeyQRCode.keyText(inImageAt: url) {
            keyText = key
        } else {
            problem = String(localized: "No ProEncrypter key code was found in this image.")
        }
    }

    private func add() {
        do {
            try contacts.add(name: name, keyText: keyText)
            name = ""
            keyText = ""
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}
