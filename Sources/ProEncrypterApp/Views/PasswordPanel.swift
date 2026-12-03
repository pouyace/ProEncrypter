import AppKit
import EncryptionCore
import SwiftUI

/// Password entry with reveal toggle, strength meter and confirmation.
struct PasswordPanel: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @State private var isRevealed = false
    @State private var showsCopiedNotice = false
    @State private var isCapsLockOn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("Password")
                    .font(.headline)
                if viewModel.requiresConfirmation {
                    Button(action: generatePassword) {
                        Label("Generate", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.borderless)
                    .help("Create a strong random password and copy it to the clipboard")
                }
                if showsCopiedNotice {
                    Label("Copied — store it safely", systemImage: "doc.on.clipboard")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .transition(.opacity)
                }
                Spacer()
                if !viewModel.password.isEmpty {
                    StrengthMeter(strength: viewModel.passwordStrength)
                }
            }

            PasswordField(title: "Password", text: $viewModel.password, isRevealed: $isRevealed)

            if isCapsLockOn {
                Label("Caps Lock is on", systemImage: "capslock.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.orange)
                    .transition(.opacity)
            }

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
        .animation(.easeOut(duration: 0.2), value: showsCopiedNotice)
        .animation(.easeOut(duration: 0.15), value: isCapsLockOn)
        .trackingCapsLock($isCapsLockOn)
    }

    private func generatePassword() {
        let password = viewModel.generatePassword()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(password, forType: .string)
        isRevealed = true
        showsCopiedNotice = true
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            showsCopiedNotice = false
        }
    }
}

private struct PasswordField: View {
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
