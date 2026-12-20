import EncryptionCore
import SwiftUI

/// The settings that matter on a phone; where results go is fixed (the app's Documents folder).
struct PhoneSettingsView: View {
    @EnvironmentObject private var preferences: PreferencesModel
    @EnvironmentObject private var identity: IdentityModel
    @EnvironmentObject private var contacts: ContactsModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Security Level", selection: $preferences.preferences.securityLevel) {
                        ForEach(SecurityLevel.allCases) { Text($0.title).tag($0) }
                    }
                } footer: {
                    Text("Higher levels make guessing a password slower, and take a little longer to open.")
                }
                Section("Encryption") {
                    Toggle("Combine Several Files into One", isOn: $preferences.preferences.combinesIntoArchive)
                    Toggle("Hide File Names", isOn: $preferences.preferences.hidesFileNames)
                    Toggle("Hide File Sizes", isOn: $preferences.preferences.hidesFileSizes)
                }
                Section {
                    Toggle("Remember Passwords in Keychain", isOn: $preferences.preferences.remembersPasswords)
                    Picker("Clear Password", selection: $preferences.preferences.passwordAutoClear) {
                        ForEach(PasswordAutoClear.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("A saved password is only used after Face ID, Touch ID or your passcode. With clearing on, passwords and previews are also wiped when you leave the app.")
                }
                myKeySection
                Section {
                    NavigationLink {
                        PhoneContactsView(contacts: contacts)
                    } label: {
                        LabeledContent {
                            Text("\(contacts.contacts.count)")
                        } label: {
                            Label("Contacts", systemImage: "person.2")
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear { identity.load() }
        }
    }

    /// The public key to give to people, so they can encrypt files for this iPhone.
    private var myKeySection: some View {
        Section {
            if let card = identity.card {
                if let code = KeyQRCode.image(for: card, scale: 8) {
                    // Big enough for another phone to scan straight off this screen.
                    Image(decorative: code, scale: 3)
                        .interpolation(.none)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("QR code of My Key")
                }
                LabeledContent("Fingerprint") {
                    Text(card.fingerprint)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                }
                Button {
                    UIPasteboard.general.string = identity.shareText
                } label: {
                    Label("Copy My Key", systemImage: "doc.on.doc")
                }
                Button {
                    identity.shareText.map { ShareSheet.present([$0]) }
                } label: {
                    Label("Share My Key", systemImage: "square.and.arrow.up")
                }
            } else if let error = identity.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
        } header: {
            Text("My Key")
        } footer: {
            Text("Give this key to people so they can encrypt files for you without a password: share it, or let them scan the code. It is public; the private half never leaves this iPhone.")
        }
    }
}
