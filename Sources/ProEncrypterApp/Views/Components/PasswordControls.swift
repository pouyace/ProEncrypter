import EncryptionCore
import SwiftUI

/// A secure field with a show/hide toggle, shared by the main window and the change-password sheet.
struct PasswordField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    @Binding var isRevealed: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "key.fill")
                .foregroundStyle(.secondary)
            Group {
                if isRevealed {
                    TextField(title, text: $text)
                } else {
                    SecureField(title, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.body.monospaced())

            Button {
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash.fill" : "eye.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help(isRevealed ? "Hide password" : "Show password")
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

/// Four-segment strength bar with a label.
struct StrengthMeter: View {
    let strength: PasswordStrength

    private let segments = PasswordStrength.allCases.filter { $0 != .empty }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(segments, id: \.self) { level in
                    Capsule()
                        .fill(level <= strength ? Theme.color(for: strength) : Color.secondary.opacity(0.2))
                        .frame(width: 22, height: 5)
                }
            }
            Text(strength.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.color(for: strength))
        }
        .animation(.easeOut(duration: 0.2), value: strength)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Password strength: \(strength.title)")
    }
}
