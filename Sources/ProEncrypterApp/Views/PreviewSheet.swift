import AVFoundation
import EncryptionCore
import PDFKit
import SwiftUI

/// Shows a decrypted file straight from memory.
struct PreviewSheet: View {
    let preview: FilePreview
    @Environment(\.dismiss) private var dismiss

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
            Image(systemName: "eye.fill")
                .foregroundStyle(Theme.accentGradient)
            Text(preview.fileName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button("Done") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(14)
    }

    @ViewBuilder
    private var content: some View {
        switch preview.content {
        case .image(let image):
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .padding(16)

        case .pdf(let document):
            PDFPreview(document: document)

        case .audio(let player):
            AudioPreview(player: player, fileName: preview.fileName)

        case .video(let video):
            VideoPreview(video: video)

        case .text(let text):
            ScrollView {
                Text(text)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }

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

    private var footer: some View {
        Label("Shown from memory only — nothing was written to disk.", systemImage: "lock.shield")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(10)
    }
}
