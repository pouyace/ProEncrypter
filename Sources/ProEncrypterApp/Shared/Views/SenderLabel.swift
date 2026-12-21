import SwiftUI

/// "From Sara" in green, or "From an unknown sender" in orange with the key's fingerprint, so
/// it can be compared with the person — and, where the screen offers it, added as a contact.
struct SenderLabel: View {
    let sender: MessageSender
    @Environment(\.addSender) private var addSender

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(sender.title, systemImage: sender.systemImage)
                .foregroundStyle(sender.isKnown ? Color.green : Color.orange)
            if !sender.isKnown {
                HStack(spacing: 8) {
                    Text(sender.fingerprint)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    if let addSender {
                        Button("Add to Contacts…") { addSender(sender) }
                            .buttonStyle(.borderless)
                            .font(.caption2)
                    }
                }
            }
        }
        .font(.caption)
    }
}

private struct AddSenderKey: EnvironmentKey {
    static let defaultValue: ((MessageSender) -> Void)? = nil
}

extension EnvironmentValues {
    /// Offers "Add to Contacts…" on unknown senders; `nil` (the Share extension) hides it.
    var addSender: ((MessageSender) -> Void)? {
        get { self[AddSenderKey.self] }
        set { self[AddSenderKey.self] = newValue }
    }
}

/// Asks for a name and saves an unknown sender as a contact; `onAdded` re-names the labels.
private struct SenderAdding: ViewModifier {
    @ObservedObject var contacts: ContactsModel
    let onAdded: () -> Void
    @State private var pending: MessageSender?
    @State private var name = ""
    @State private var problem: String?

    func body(content: Content) -> some View {
        content
            .environment(\.addSender) { sender in
                name = ""
                pending = sender
            }
            .alert("Add to Contacts", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                TextField("Name", text: $name)
                Button("Add") { add() }
                Button("Cancel", role: .cancel) {}
            } message: {
                // The fingerprint is compared with the person before trusting the name.
                Text(pending?.fingerprint ?? "")
            }
            .alert(
                "Could Not Add Contact",
                isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
                actions: { Button("OK", role: .cancel) {} },
                message: { Text(problem ?? "") }
            )
    }

    private func add() {
        guard let pending else { return }
        do {
            try contacts.add(name: name, keyText: pending.keyText)
            onAdded()
        } catch {
            problem = error.localizedDescription
        }
    }
}

extension View {
    /// Lets `SenderLabel`s inside add their unknown sender to `contacts`.
    func addingSenders(to contacts: ContactsModel, onAdded: @escaping () -> Void) -> some View {
        modifier(SenderAdding(contacts: contacts, onAdded: onAdded))
    }
}
