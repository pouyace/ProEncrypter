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
        } header: {
            Label("Contacts", systemImage: "person.2")
        }
        .onChange(of: keyText) { _ in problem = nil }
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
