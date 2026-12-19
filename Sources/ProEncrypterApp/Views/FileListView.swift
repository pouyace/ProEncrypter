import AppKit
import EncryptionCore
import SwiftUI

/// The queue of files and their individual progress.
struct FileListView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    /// Opens the re-encrypt sheet; `keepingPassword` makes it a security-level upgrade.
    /// Several files when the row is part of a multi-selection.
    let onChangePassword: (_ items: [FileItem], _ keepingPassword: Bool) -> Void
    @EnvironmentObject private var preferencesModel: PreferencesModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                if !viewModel.weakerItems.isEmpty {
                    Button {
                        viewModel.upgradeWeakerFiles()
                    } label: {
                        Label(viewModel.upgradeTitle, systemImage: "arrow.up.forward.circle")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.orange)
                    .disabled(!viewModel.canUpgradeWeakerFiles)
                    .help(Text("Re-encrypts them at \(preferencesModel.preferences.securityLevel.title) security with the typed or saved password; passwords stay the same."))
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
                                isSelected: viewModel.isSelected(item),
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
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { proxy.scrollTo(id) }
                }
            }
            .frame(minHeight: 80, maxHeight: .infinity)
        }
        .card()
    }

    private func actions(for item: FileItem) -> FileRowView.Actions {
        let canChangePassword = item.operation == .decrypt && item.status == .pending && !viewModel.isProcessing
        return FileRowView.Actions(
            // ⌘-click adds to or removes from the selection, as in Finder.
            select: { viewModel.select(item, extending: NSEvent.modifierFlags.contains(.command)) },
            remove: { viewModel.remove(item) },
            forgetPassword: { viewModel.forgetPassword(for: item) },
            changePassword: canChangePassword ? { onChangePassword(viewModel.passwordChangeGroup(for: item), false) } : nil,
            upgradeSecurity: canChangePassword && item.isWeaker(than: preferencesModel.preferences.securityLevel)
                ? { onChangePassword([item], true) }
                : nil,
            verify: viewModel.canVerify(item) ? { viewModel.verify(item) } : nil,
            // The block is ciphertext, so it stays on the clipboard until pasted.
            copyAsTextBlock: viewModel.canCopyAsTextBlock(item)
                ? { viewModel.textBlock(for: item).map { SensitiveClipboard.shared.copy($0, sensitive: false) } }
                : nil
        )
    }

    /// Pending encrypted files get a preview button; everything else gets none.
    private func previewAction(for item: FileItem) -> FileRowView.PreviewAction? {
        guard item.operation == .decrypt, item.status == .pending else { return nil }
        let password = viewModel.password
        let keyfile = viewModel.keyfile?.keyfile
        return FileRowView.PreviewAction(
            isEnabled: PreviewCoordinator.canPreview(item, viewModel: viewModel, previewModel: previewModel),
            isLoading: previewModel.loadingItemID == item.id,
            perform: { previewModel.show(item, password: password, keyfile: keyfile) }
        )
    }
}
