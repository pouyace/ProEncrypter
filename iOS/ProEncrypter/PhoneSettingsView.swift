import EncryptionCore
import SwiftUI

/// The settings that matter on a phone; where results go is fixed (the app's Documents folder).
struct PhoneSettingsView: View {
    @EnvironmentObject private var preferences: PreferencesModel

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
            }
            .navigationTitle("Settings")
        }
    }
}
