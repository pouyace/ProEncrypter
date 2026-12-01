import EncryptionCore
import SwiftUI

/// Password entry with reveal toggle, strength meter and confirmation.
struct PasswordPanel: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @State private var isRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Password")
                    .font(.headline)
                Spacer()
                if !viewModel.password.isEmpty {
                    StrengthMeter(strength: viewModel.passwordStrength)
                }
            }

            PasswordField(title: "Password", text: $viewModel.password, isRevealed: $isRevealed)

            if viewModel.requiresConfirmation {
                PasswordField(title: "Confirm password", text: $viewModel.confirmation, isRevealed: $isRevealed)
                if viewModel.showsMismatchWarning {
                    Label("Passwords don't match", systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Label(
                "There is no way to recover a forgotten password. Keep it somewhere safe.",
                systemImage: "info.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .card()
        .animation(.easeOut(duration: 0.2), value: viewModel.requiresConfirmation)
    }
}

private struct PasswordField: View {
    let title: String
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

private struct StrengthMeter: View {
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
