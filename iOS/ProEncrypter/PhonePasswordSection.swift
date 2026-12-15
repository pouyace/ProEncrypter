import EncryptionCore
import UIKit
import UniformTypeIdentifiers
import SwiftUI

/// Password, confirmation (only when encrypting), strength, and a generator.
struct PhonePasswordSection: View {
    @ObservedObject var viewModel: EncryptionViewModel
    let chooseKeyfile: () -> Void

    var body: some View {
        Section {
            SecureField("Password", text: $viewModel.password)
                .textContentType(.password)
            if viewModel.requiresConfirmation {
                SecureField("Confirm Password", text: $viewModel.confirmation)
                    .textContentType(.password)
            }
            if viewModel.showsMismatchWarning {
                Label("The passwords do not match.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .font(.footnote)
            }
            if viewModel.passwordStrength != .empty {
                HStack {
                    ProgressView(value: Double(viewModel.passwordStrength.rawValue), total: Double(PasswordStrength.strong.rawValue))
                        .tint(strengthColor)
                    Text(viewModel.passwordStrength.title)
                        .font(.caption)
                        .foregroundStyle(strengthColor)
                }
            }
            if viewModel.requiresConfirmation {
                Button {
                    let password = viewModel.generatePassword()
                    // Shown once so it can be written down; it is in the fields already.
                    copyPrivately(password)
                } label: {
                    Label("Generate Strong Password (Copies It)", systemImage: "wand.and.stars")
                }
            }
            PhoneKeyfileRow(viewModel: viewModel, chooseKeyfile: chooseKeyfile)
        } header: {
            Text("Password")
        } footer: {
            Text("There is no way to recover a file if its password is lost.")
        }
    }

    private var strengthColor: Color {
        switch viewModel.passwordStrength {
        case .empty, .weak: return .red
        case .fair: return .orange
        case .good: return .yellow
        case .strong: return .green
        }
    }
}

/// Copies text that only this device can paste, and only for two minutes.
func copyPrivately(_ text: String) {
    UIPasteboard.general.setItems(
        [[UTType.utf8PlainText.identifier: text]],
        options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)]
    )
}
