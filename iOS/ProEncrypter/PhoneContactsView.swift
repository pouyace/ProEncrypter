import EncryptionCore
import SwiftUI

/// Settings › Contacts: people to encrypt files for. Swipe to remove, + to add from a pasted key.
struct PhoneContactsView: View {
    @ObservedObject var contacts: ContactsModel
    @State private var isAdding = false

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
                }
            }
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
}

/// Name plus a pasted key; the fingerprint shows as soon as the key is valid.
private struct PhoneAddContactView: View {
    @ObservedObject var contacts: ContactsModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var keyText = ""
    @State private var problem: String?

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
