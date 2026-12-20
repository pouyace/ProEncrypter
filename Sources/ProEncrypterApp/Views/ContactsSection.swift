import EncryptionCore
import SwiftUI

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
            TextField("Key (pxkey1:…)", text: $keyText)
                .font(.system(.body, design: .monospaced))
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
