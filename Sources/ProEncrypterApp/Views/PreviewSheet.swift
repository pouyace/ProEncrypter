import AppKit
import AVFoundation
import EncryptionCore
import PDFKit
import SwiftUI

/// Shows a decrypted file straight from memory; for an archive, its list or one of its files.
struct PreviewSheet: View {
    let preview: FilePreview
    @ObservedObject var model: PreviewModel
    @Environment(\.dismiss) private var dismiss

    /// A file opened from the archive's list replaces the list until "Back".
    private var shown: FilePreview { model.entryPreview ?? preview }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(minWidth: 520, idealWidth: 720, minHeight: 420, idealHeight: 560)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if model.entryPreview != nil {
                Button(action: model.closeEntryPreview) {
                    Label("Back", systemImage: "chevron.backward")
                }
                .keyboardShortcut("[", modifiers: .command)
            }
            if let data = shown.data {
                FileDragHandle(fileName: shown.fileName, data: data)
                    .frame(width: 24, height: 24)
            } else if model.entryPreview == nil {
                Image(systemName: "eye.fill")
                    .foregroundStyle(Theme.accentGradient)
            }
            Text(shown.fileName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if case .text(let text) = shown.content {
                // Same clipboard rules as ⌘C in the text: concealed and cleared after a minute.
                Button {
                    SensitiveClipboard.shared.copy(text)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .labelStyle(.iconOnly)
                .help("Copy the whole text; the clipboard is cleared again after a minute")
            }
            if shown.data != nil {
                Button {
                    model.openInDefaultApp(shown)
                } label: {
                    Label("Open in Default App", systemImage: "arrow.up.forward.app")
                }
                .labelStyle(.iconOnly)
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .help("Open in the app that usually opens this kind of file. The temporary copy is deleted when the Mac locks or ProEncrypter quits.")
                Button(action: saveShownFile) {
                    Label("Save As…", systemImage: "square.and.arrow.down")
                }
                .labelStyle(.iconOnly)
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .help("Save a decrypted copy of this file")
            }
            Button("Done") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(14)
    }

    @ViewBuilder
    private var content: some View {
        switch shown.content {
        case .image(let image):
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .padding(16)

        case .pdf(let document):
            PDFPreview(document: document)

        case .audio(let player):
            AudioPreview(player: player, fileName: shown.fileName)

        case .archive(let entries):
            ArchivePreview(entries: entries, model: model)

        case .video(let video):
            VideoPreview(video: video)

        case .text(let text):
            FindableTextView(text: text)

        case .unsupported(let byteCount):
            VStack(spacing: 10) {
                Image(systemName: "doc.questionmark")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(.secondary)
                Text("No preview for this kind of file")
                    .font(.headline)
                Text("\(ByteSize.format(byteCount)) decrypted successfully — the password is correct. Decrypt the file to open it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
        }
    }

    private func saveShownFile() {
        let file = shown
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.fileName
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url, model.save(file, to: url) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    private var footer: some View {
        Label("Shown from memory only — nothing was written to disk.", systemImage: "lock.shield")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(10)
    }
}
