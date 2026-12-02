import EncryptionCore
import SwiftUI

/// The ⌘, window: security level and default options.
struct SettingsView: View {
    @EnvironmentObject private var preferencesModel: PreferencesModel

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
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}
