import AppKit
import EncryptionCore
import SwiftUI

/// The files inside an encrypted archive. Double-click one to look at it from memory, or select
/// some (⌘-click, ⌘A) and restore only those.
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
                    if model.loadingEntryPath == entry.path {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(ByteSize.format(Int64(clamping: entry.byteCount)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .contextMenu(forSelectionType: String.self) { paths in
                if paths.count == 1, let path = paths.first {
                    Button("Preview") { model.previewEntry(path) }
                        .disabled(!model.canPreviewEntry)
                }
            } primaryAction: { paths in
                // Double-click or Return on one file opens it.
                if paths.count == 1, let path = paths.first { model.previewEntry(path) }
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
            Button("Preview") {
                if let path = selection.first { model.previewEntry(path) }
            }
                .disabled(selection.count != 1 || !model.canPreviewEntry)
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
