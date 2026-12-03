import AppKit
import EncryptionCore
import SwiftUI

/// The queue of files and their individual progress.
struct FileListView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    /// Opens the re-encrypt sheet; `keepingPassword` makes it a security-level upgrade.
    let onChangePassword: (_ item: FileItem, _ keepingPassword: Bool) -> Void
    @EnvironmentObject private var preferencesModel: PreferencesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Files")
                    .font(.headline)
                Text("\(viewModel.items.count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
                Spacer()
                if viewModel.hasFinishedItems {
                    Button("Clear Finished", action: viewModel.clearFinished)
                        .buttonStyle(.borderless)
                }
                Button("Remove All", action: viewModel.removeAll)
                    .buttonStyle(.borderless)
                    .disabled(viewModel.isProcessing)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(viewModel.items) { item in
                            FileRowView(
                                item: item,
                                isSelected: viewModel.selectedItemID == item.id,
                                preferredLevel: preferencesModel.preferences.securityLevel,
                                preview: previewAction(for: item),
                                actions: actions(for: item)
                            )
                        }
                    }
                }
                // Keep the keyboard selection visible.
                .onChange(of: viewModel.selectedItemID) { id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) }
                }
            }
            .frame(minHeight: 80, maxHeight: .infinity)
        }
        .card()
    }

    private func actions(for item: FileItem) -> FileRowView.Actions {
        let canChangePassword = item.operation == .decrypt && item.status == .pending && !viewModel.isProcessing
        return FileRowView.Actions(
            select: { viewModel.select(item) },
            remove: { viewModel.remove(item) },
            forgetPassword: { viewModel.forgetPassword(for: item) },
            changePassword: canChangePassword ? { onChangePassword(item, false) } : nil,
            upgradeSecurity: canChangePassword && item.isWeaker(than: preferencesModel.preferences.securityLevel)
                ? { onChangePassword(item, true) }
                : nil
        )
    }

    /// Pending encrypted files get a preview button; everything else gets none.
    private func previewAction(for item: FileItem) -> FileRowView.PreviewAction? {
        guard item.operation == .decrypt, item.status == .pending else { return nil }
        let password = viewModel.password
        return FileRowView.PreviewAction(
            isEnabled: PreviewCoordinator.canPreview(item, viewModel: viewModel, previewModel: previewModel),
            isLoading: previewModel.loadingItemID == item.id,
            perform: { previewModel.show(item, password: password) }
        )
    }
}

struct FileRowView: View {
    struct PreviewAction {
        let isEnabled: Bool
        let isLoading: Bool
        let perform: () -> Void
    }

    let item: FileItem
    let isSelected: Bool
    /// The level new files get; older, weaker files are flagged.
    let preferredLevel: SecurityLevel
    let preview: PreviewAction?
    /// What the row's buttons and context menu can do; `nil` hides an action.
    struct Actions {
        let select: () -> Void
        let remove: () -> Void
        let forgetPassword: () -> Void
        let changePassword: (() -> Void)?
        let upgradeSecurity: (() -> Void)?
    }

    let actions: Actions

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 12) {
            FileIconView(category: item.category)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    OperationBadge(operation: item.operation)
                    if item.hasRememberedPassword {
                        Image(systemName: "key.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .help("Password saved in Keychain")
                    }
                    if let level = item.securityLevel {
                        SecurityBadge(level: level, preferredLevel: preferredLevel)
                    }
                    Text(item.formattedSize)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)
            statusView
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(isHovering ? 0.06 : 0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(isSelected ? 0.5 : 0), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: actions.select)
        .onHover { isHovering = $0 }
        .draggingFile(item.status.output)
        .contextMenu {
            if let output = item.status.output {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([output]) }
            }
            if let changePassword = actions.changePassword {
                Button("Change Password…", action: changePassword)
            }
            if let upgradeSecurity = actions.upgradeSecurity {
                Button("Upgrade Security…", action: upgradeSecurity)
            }
            if item.hasRememberedPassword {
                Button("Forget Saved Password", action: actions.forgetPassword)
            }
        }
    }

    @ViewBuilder
    private func previewButton(_ preview: PreviewAction) -> some View {
        if preview.isLoading {
            ProgressView()
                .controlSize(.small)
        } else {
            Button(action: preview.perform) {
                Image(systemName: "eye.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.accentGradient)
            }
            .buttonStyle(.borderless)
            .disabled(!preview.isEnabled)
            .help(preview.isEnabled ? "Preview without saving" : "Enter the password to preview")
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch item.status {
        case .pending:
            HStack(spacing: 10) {
                if let preview {
                    previewButton(preview)
                }
                Button(action: actions.remove) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .opacity(isHovering ? 1 : 0.4)
                .help("Remove from list")
            }

        case .processing(let progress):
            ProgressRing(progress: progress)

        case .completed(let output):
            HStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([output])
                } label: {
                    Image(systemName: "magnifyingglass.circle.fill")
                }
                .buttonStyle(.borderless)
                .help("Show in Finder")
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            .font(.title3)

        case .failed(let message):
            HStack(spacing: 6) {
                Text(message)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 200, alignment: .trailing)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
            }
            .foregroundStyle(.red)
            .help(message)

        case .cancelled:
            Text("Cancelled")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct FileIconView: View {
    let category: FileCategory

    var body: some View {
        Image(systemName: Theme.symbol(for: category))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Theme.color(for: category).gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The level an encrypted file was locked with; orange when weaker than the current setting.
private struct SecurityBadge: View {
    let level: SecurityLevel
    let preferredLevel: SecurityLevel

    var body: some View {
        let isWeaker = level < preferredLevel
        Label(level.title, systemImage: isWeaker ? "exclamationmark.shield" : "shield.lefthalf.filled")
            .font(.caption2)
            .foregroundStyle(isWeaker ? Color.orange : Color.secondary)
            .help(isWeaker
                ? Text("Weaker than your current setting (\(preferredLevel.title)). Right-click › Upgrade Security… to re-encrypt it.")
                : Text("Security level this file was encrypted with"))
    }
}

private struct OperationBadge: View {
    let operation: FileItem.Operation

    var body: some View {
        let isEncrypt = operation == .encrypt
        Label(isEncrypt ? "Encrypt" : "Decrypt", systemImage: isEncrypt ? "lock.fill" : "lock.open.fill")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(isEncrypt ? Color.purple : Color.teal)
            .background((isEncrypt ? Color.purple : Color.teal).opacity(0.15), in: Capsule())
    }
}

private struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 3)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Theme.accentGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.15), value: progress)
        }
        .frame(width: 22, height: 22)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

private extension View {
    /// Finished rows can be dragged straight to Finder, Mail or any other app.
    @ViewBuilder
    func draggingFile(_ url: URL?) -> some View {
        if let url {
            onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        } else {
            self
        }
    }
}
