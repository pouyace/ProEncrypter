import EncryptionCore
import SwiftUI

/// One queued file: icon, name, size, and what happened to it.
struct PhoneFileRow: View {
    let item: FileItem
    let isLoadingPreview: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(item.operation == .decrypt ? Color.indigo : Color.teal)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                status
            }
            Spacer()
            if isLoadingPreview {
                ProgressView()
            } else if item.status.output != nil {
                Image(systemName: "square.and.arrow.up").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var status: some View {
        switch item.status {
        case .pending:
            ((item.operation == .encrypt ? Text("Encrypt") : Text("Decrypt")) + Text(verbatim: " · " + item.formattedSize))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .processing(let progress):
            ProgressView(value: progress)
        case .completed(let output):
            Label(output.lastPathComponent, systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
            if let sender = item.sender {
                SenderLabel(sender: sender)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.red)
        case .cancelled:
            Text("Cancelled").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var symbol: String {
        switch item.category {
        case .image: return "photo"
        case .movie: return "film"
        case .audio: return "waveform"
        case .text: return "doc.text"
        case .archive: return "archivebox"
        case .encrypted: return "lock.doc.fill"
        case .other: return "doc"
        }
    }
}
