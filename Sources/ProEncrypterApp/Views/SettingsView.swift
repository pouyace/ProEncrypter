import EncryptionCore
import SwiftUI

/// The ⌘, window: security level, default options and interface language.
struct SettingsView: View {
    @EnvironmentObject private var preferencesModel: PreferencesModel
    @EnvironmentObject private var identity: IdentityModel
    @EnvironmentObject private var contacts: ContactsModel
    @State private var didCopyKey = false
    @State private var language = Self.languageAtLaunch

    private let languageStore = LanguageStore()
    /// Read once: the language the running app is actually displayed in.
    private static let languageAtLaunch = LanguageStore().selection

    var body: some View {
        Form {
            Section {
                Picker("Security level", selection: $preferencesModel.preferences.securityLevel) {
                    ForEach(SecurityLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
                .pickerStyle(.segmented)

                Text(preferencesModel.preferences.securityLevel.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Applies to newly encrypted files. Existing files always open, whatever the level.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } header: {
                Label("Encryption", systemImage: "lock.shield")
            }

            Section {
                OutputFolderRow(directory: $preferencesModel.preferences.outputDirectory)
                EncryptionOptionToggles(preferences: $preferencesModel.preferences)
                    .toggleStyle(.switch)
            } header: {
                Label("Defaults", systemImage: "slider.horizontal.3")
            }

            Section {
                Toggle(isOn: $preferencesModel.preferences.remembersPasswords) {
                    Label("Save passwords in Keychain", systemImage: "key")
                }
                .toggleStyle(.switch)
                Text("Each newly encrypted file's password is stored in your login Keychain, so you can open it here without typing. Anyone using your unlocked Mac account could open those files too.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(isOn: $preferencesModel.preferences.remembersKeyfileLocation) {
                    Label("Remember where the keyfile is", systemImage: "key.horizontal")
                }
                .toggleStyle(.switch)
                Text("Only its location is saved, never its contents, so you can choose it again with one click. It is still cleared with the password.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Clear typed password", selection: $preferencesModel.preferences.passwordAutoClear) {
                    ForEach(PasswordAutoClear.allCases) { option in
                        Text(verbatim: option.title).tag(option)
                    }
                }
                Text("After this much time unused, and whenever the Mac sleeps or the screen locks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Delete opened copies when the preview closes", isOn: $preferencesModel.preferences.removesOpenedCopiesOnClose)
                Text("Files opened in another app from a preview are decrypted copies. They are always deleted when ProEncrypter quits; with this on, also as soon as the preview closes, so save your changes in the other app first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Label("Passwords", systemImage: "key.horizontal")
            }

            Section {
                if let card = identity.card {
                    LabeledContent("Fingerprint") {
                        Text(card.fingerprint)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    if let code = KeyQRCode.image(for: card, scale: 4) {
                        HStack {
                            Spacer()
                            Image(decorative: code, scale: 2)
                                .interpolation(.none)
                                .accessibilityLabel("QR code of My Key")
                            Spacer()
                        }
                    }
                    HStack {
                        Text(card.text)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button {
                            identity.shareText.map { SensitiveClipboard.shared.copy($0, sensitive: false) }
                            didCopyKey = true
                        } label: {
                            Label(didCopyKey ? "Copied" : "Copy", systemImage: didCopyKey ? "checkmark" : "doc.on.doc")
                        }
                    }
                } else if let error = identity.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                Text("Give this key to people so they can encrypt files for you without a password: copy it, or let them scan the code. It is public; the private half never leaves this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Label("My Key", systemImage: "person.badge.key")
            }
            .onAppear { identity.load() }

            ContactsSection(contacts: contacts)

            Section {
                Picker("Language", selection: $language) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(verbatim: option.title).tag(option)
                    }
                }
                .onChange(of: language) { languageStore.select($0) }

                if !LanguageStore.hasTranslations(for: language) {
                    // Not localized on purpose: this build has no translations to show it in.
                    Text(verbatim: "This copy has no \(language.title) translation, so it stays in English. Translations are only in the packaged app: run scripts/run-app.sh (instead of swift run).")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if language != Self.languageAtLaunch {
                    HStack {
                        Text("Takes effect after ProEncrypter restarts.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if AppRelauncher.isAvailable {
                            Button("Restart Now") { AppRelauncher.relaunch() }
                        }
                    }
                }
            } header: {
                Label("Language", systemImage: "globe")
            }
        }
        .formStyle(.grouped)
        // The grouped form scrolls inside a window that fits small screens; growing to the full
        // height made the window taller than the screen once Contacts was added.
        .scrollIndicators(.visible)
        .frame(width: 480, height: 560)
    }
}
