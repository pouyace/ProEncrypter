import SwiftUI

/// The single main window: drop files, choose a password, go.
struct ContentView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    @ObservedObject var changePasswordModel: ChangePasswordModel
    @ObservedObject var textModel: TextEncryptionModel
    @EnvironmentObject private var contacts: ContactsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            BackgroundView()

            VStack(spacing: 18) {
                HeaderView(onEncryptText: textModel.present)

                DropZoneView(
                    isCompact: !viewModel.items.isEmpty,
                    onDrop: viewModel.add,
                    onBrowse: viewModel.requestFileImport
                )

                if !viewModel.items.isEmpty {
                    FileListView(
                        viewModel: viewModel,
                        previewModel: previewModel,
                        onChangePassword: { changePasswordModel.begin($0, keepingPassword: $1, keyfile: viewModel.keyfile?.keyfile) }
                    )
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                }

                PasswordPanel(viewModel: viewModel)
                    // Each sheet hangs off a different view so they never compete.
                    .sheet(isPresented: $textModel.isPresented, onDismiss: textModel.dismiss) {
                        TextEncryptionSheet(model: textModel)
                            .environmentObject(contacts)
                            // A sheet presents its own alerts.
                            .addingSenders(to: contacts) { [viewModel, textModel] in
                                viewModel.refreshSenders()
                                textModel.refreshSender()
                            }
                    }
                ActionBar(viewModel: viewModel)
            }
            .padding(24)
            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: viewModel.items.isEmpty)
            // Attached to the inner stack so it never competes with the preview sheet below.
            .sheet(isPresented: Binding(
                get: { changePasswordModel.isPresented },
                set: { if !$0 { changePasswordModel.dismiss() } }
            )) {
                ChangePasswordSheet(model: changePasswordModel)
            }
        }
        .fileImporter(
            isPresented: $viewModel.isFileImporterPresented,
            allowedContentTypes: [.item, .folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result { viewModel.add(urls) }
        }
        .background(ListKeyMonitor { handleListKey($0, fromSheet: $1) })
        .sheet(item: $previewModel.preview) { preview in
            PreviewSheet(preview: preview, model: previewModel)
        }
        .alert(
            viewModel.verification?.title ?? "",
            isPresented: Binding(
                get: { viewModel.verification != nil },
                set: { if !$0 { viewModel.verification = nil } }
            ),
            presenting: viewModel.verification,
            actions: { _ in Button("OK", role: .cancel) {} },
            message: { Text($0.message) }
        )
        .alert(
            "Can't preview this file",
            isPresented: Binding(
                get: { previewModel.errorMessage != nil },
                set: { if !$0 { previewModel.errorMessage = nil } }
            ),
            actions: { Button("OK", role: .cancel) {} },
            message: { Text(previewModel.errorMessage ?? "") }
        )
    }

    /// Finder-like list keys: Space toggles a preview, arrows move the selection, ⌫ removes the row.
    private func handleListKey(_ key: ListKey, fromSheet: Bool) -> Bool {
        if key == .space, previewModel.preview != nil {
            previewModel.preview = nil
            return true
        }
        guard !fromSheet, !viewModel.items.isEmpty else { return false }
        switch key {
        case .space:
            return PreviewCoordinator.previewSelection(viewModel: viewModel, previewModel: previewModel)
        case .up:
            viewModel.moveSelection(by: -1)
        case .down:
            viewModel.moveSelection(by: 1)
        case .delete:
            guard viewModel.selectedItem != nil else { return false }
            viewModel.removeSelected()
        }
        return true
    }
}

private struct BackgroundView: View {
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            Circle()
                .fill(Color.purple.opacity(0.22))
                .frame(width: 420)
                .blur(radius: 120)
                .offset(x: -220, y: -260)
            Circle()
                .fill(Color.blue.opacity(0.18))
                .frame(width: 380)
                .blur(radius: 120)
                .offset(x: 240, y: 280)
        }
        .ignoresSafeArea()
    }
}

private struct HeaderView: View {
    let onEncryptText: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .purple.opacity(0.4), radius: 8, y: 3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("ProEncrypter")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("AES-256 encryption for your photos, videos and documents")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Button(action: onEncryptText) {
                Label("Text", systemImage: "text.bubble")
            }
            .help("Encrypt a message to paste into a chat or email, or decrypt one (⌘T)")
        }
        .padding(.top, 8)
    }
}
