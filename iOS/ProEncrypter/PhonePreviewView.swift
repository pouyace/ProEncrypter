import AVKit
import EncryptionCore
import PDFKit
import SwiftUI

/// A decrypted file shown from memory. "Share" hands a short-lived private copy to the share
/// sheet; archives list their files and can restore them all into the app's Documents folder.
struct PhonePreviewView: View {
    @ObservedObject var model: PreviewModel
    let preview: FilePreview

    var body: some View {
        NavigationStack {
            Group {
                if let entry = model.entryPreview {
                    PhonePreviewContent(preview: entry)
                } else if case .archive(let entries) = preview.content {
                    archiveList(entries)
                } else {
                    PhonePreviewContent(preview: preview)
                }
            }
            .navigationTitle(shown.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if model.entryPreview != nil {
                        Button("Back") { model.closeEntryPreview() }
                    } else {
                        Button("Done") { model.dismiss() }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if shown.data != nil {
                        Button {
                            model.openInDefaultApp(shown)
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    private var shown: FilePreview { model.entryPreview ?? preview }

    private func archiveList(_ entries: [ArchiveEntry]) -> some View {
        List {
            Section {
                ForEach(entries, id: \.path) { entry in
                    Button {
                        model.previewEntry(entry.path)
                    } label: {
                        HStack {
                            Text(entry.path).foregroundStyle(.primary)
                            Spacer()
                            if model.loadingEntryPath == entry.path {
                                ProgressView()
                            } else {
                                Text(ByteSize.format(Int64(clamping: entry.byteCount)))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(!model.canPreviewEntry)
                }
            } footer: {
                Text("\(entries.count) files. Tap one to preview it.")
            }
            Section {
                Button {
                    model.extract(Set(entries.map(\.path)), into: Self.documentsFolder)
                } label: {
                    if model.isExtracting {
                        ProgressView()
                    } else {
                        Label("Decrypt All to Files", systemImage: "tray.and.arrow.down")
                    }
                }
                .disabled(!model.canExtract)
                if let folder = model.extractedFolder {
                    Label("Saved in “\(folder.lastPathComponent)” in Files › On My iPhone › ProEncrypter.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.footnote)
                }
            }
        }
    }

    private static var documentsFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
}

/// The body of one decrypted file, by kind.
struct PhonePreviewContent: View {
    let preview: FilePreview

    var body: some View {
        switch preview.content {
        case .image(let image):
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .pdf(let document):
            PDFDocumentView(document: document)
        case .audio(let player):
            AudioPreview(player: player)
        case .video(let video):
            VideoPreview(video: video)
        case .text(let text):
            ScrollView {
                Text(text)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .safeAreaInset(edge: .bottom) {
                Button { copyPrivately(text) } label: { Label("Copy", systemImage: "doc.on.doc") }
                    .buttonStyle(.borderedProminent)
                    .padding()
            }
        case .archive(let entries):
            Text("\(entries.count) files")
        case .unsupported(let byteCount):
            ContentUnavailable(
                symbol: "doc.questionmark",
                title: String(localized: "No Preview"),
                message: String(localized: "This kind of file (\(ByteSize.format(byteCount))) cannot be shown here. Use Share to open it in another app.")
            )
        }
    }
}

private struct ContentUnavailable: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 48)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding()
    }
}

private struct PDFDocumentView: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = document
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

private struct VideoPreview: View {
    let video: InMemoryVideo
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear { player = AVPlayer(playerItem: AVPlayerItem(asset: video.asset)) }
            .onDisappear { player?.pause() }
    }
}

private struct AudioPreview: View {
    let player: AVAudioPlayer
    @State private var isPlaying = false

    var body: some View {
        Button {
            if player.isPlaying { player.pause() } else { player.play() }
            isPlaying = player.isPlaying
        } label: {
            Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                .font(.system(size: 72))
        }
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
        .onDisappear { player.stop() }
    }
}
