import AppKit
import EncryptionCore
import SwiftUI

/// The files inside an encrypted archive. Select some (⌘-click, ⌘A) and restore only those.
struct ArchivePreview: View {
    let entries: [ArchiveEntry]
    @ObservedObject var model: PreviewModel
    @State private var selection = Set<String>()

    var body: some View {
        VStack(spacing: 0) {
            List(entries, id: \.path, selection: $selection) { entry in
                HStack {
                    Image(systemName: "doc")
                        .foregroundStyle(.secondary)
                    Text(entry.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(ByteSize.format(Int64(clamping: entry.byteCount)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Divider()
            actions
                .padding(10)
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Text(String(localized: "\(entries.count) files"))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let folder = model.extractedFolder {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .buttonStyle(.link)
            }
            Spacer()
            if model.isExtracting {
                ProgressView()
                    .controlSize(.small)
            }
            Button("Select All") { selection = Set(entries.map(\.path)) }
                .disabled(selection.count == entries.count)
            Button("Decrypt Selected…", action: chooseFolderAndExtract)
                .disabled(selection.isEmpty || !model.canExtract)
        }
    }

    private func chooseFolderAndExtract() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Decrypt Here")
        if panel.runModal() == .OK, let folder = panel.url {
            model.extract(selection, into: folder)
        }
    }
}
