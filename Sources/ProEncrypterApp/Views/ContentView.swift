import SwiftUI

/// The single main window: drop files, choose a password, go.
struct ContentView: View {
    @StateObject private var viewModel = EncryptionViewModel()
    @State private var isImporterPresented = false

    var body: some View {
        ZStack {
            BackgroundView()

            VStack(spacing: 18) {
                HeaderView()

                DropZoneView(
                    isCompact: !viewModel.items.isEmpty,
                    onDrop: viewModel.add,
                    onBrowse: { isImporterPresented = true }
                )

                if !viewModel.items.isEmpty {
                    FileListView(viewModel: viewModel)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                PasswordPanel(viewModel: viewModel)
                ActionBar(viewModel: viewModel)
            }
            .padding(24)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.items.isEmpty)
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.item, .folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result { viewModel.add(urls) }
        }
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
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .purple.opacity(0.4), radius: 8, y: 3)

            VStack(alignment: .leading, spacing: 2) {
                Text("ProEncrypter")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("AES-256 encryption for your photos, videos and documents")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 8)
    }
}
