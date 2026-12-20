import SwiftUI

/// "From Sara" in green, or "From an unknown sender" in orange with the key's fingerprint, so
/// it can be compared with the person or added as a contact.
struct SenderLabel: View {
    let sender: MessageSender

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(sender.title, systemImage: sender.systemImage)
                .foregroundStyle(sender.isKnown ? Color.green : Color.orange)
            if !sender.isKnown {
                Text(sender.fingerprint)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .font(.caption)
    }
}
