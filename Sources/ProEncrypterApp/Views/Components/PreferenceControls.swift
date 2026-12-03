import AppKit
import SwiftUI

/// "Save to: <folder>  Reset  Choose…" — used in the main window and in Settings.
struct OutputFolderRow: View {
    @Binding var directory: URL?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "folder.fill")
                .foregroundStyle(.secondary)
            Text("Save to:")
                .foregroundStyle(.secondary)
            Text(directory?.lastPathComponent ?? String(localized: "Same folder as original"))
                .fontWeight(.medium)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(directory?.path ?? "")
            Spacer()
            if directory != nil {
                Button("Reset") { directory = nil }
                    .buttonStyle(.borderless)
            }
            Button("Choose…") {
                if let url = Self.chooseFolder() { directory = url }
            }
            .buttonStyle(.borderless)
        }
    }

    private static func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Choose")
        return panel.runModal() == .OK ? panel.url : nil
    }
}

/// The encryption switches, laid out by the caller.
struct EncryptionOptionToggles: View {
    @Binding var preferences: Preferences

    var body: some View {
        Toggle(isOn: $preferences.hidesFileNames) {
            Label("Hide file names", systemImage: "eye.slash")
        }
        .help("Encrypted files get a random name. The real name is restored when decrypting.")

        Toggle(isOn: $preferences.hidesFileSizes) {
            Label("Hide exact file sizes", systemImage: "ruler")
        }
        .help("Encrypted files are padded to a size step (never more than 12 percent larger), so their length does not give away the original size.")

        Toggle(isOn: $preferences.removesOriginals) {
            Label("Move originals to Trash", systemImage: "trash")
        }
        .help("After encrypting, the new file is verified with your password; only then is the original moved to the Trash.")

        Toggle(isOn: $preferences.combinesIntoArchive) {
            Label("One archive", systemImage: "archivebox")
        }
        .help("Encrypt all selected files into a single .pxenc archive. Decrypting it recreates them in a folder.")
    }
}
