import SwiftUI

/// Three tabs: the file queue, text blocks, and settings.
struct PhoneRootView: View {
    /// Raw values are stored, so renaming a case would forget the saved tab once.
    private enum Tab: String {
        case files, text, settings
    }

    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    @ObservedObject var textModel: TextEncryptionModel
    @ObservedObject var changePasswordModel: ChangePasswordModel
    let imports: ImportedFileStore
    /// Home Screen quick actions, delivered by the scene delegate.
    @ObservedObject var quickActions: QuickActionInbox

    /// Reopens where the user left off; a quick action or an opened file still picks its own tab.
    @AppStorage("selectedTab") private var tab = Tab.files
    @State private var isPhotoPickerPresented = false
    @State private var openProblem: String?

    var body: some View {
        TabView(selection: $tab) {
            PhoneFilesView(
                viewModel: viewModel,
                previewModel: previewModel,
                changePasswordModel: changePasswordModel,
                imports: imports,
                isPhotoPickerPresented: $isPhotoPickerPresented
            )
                .tabItem { Label("Files", systemImage: "lock.doc") }
                .tag(Tab.files)
            PhoneTextView(model: textModel)
                .tabItem { Label("Text", systemImage: "text.bubble") }
                .tag(Tab.text)
            PhoneSettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .tint(.indigo)
        .onOpenURL(perform: receive)
        .onAppear {
            // A file copied as a text block, saved again from the Text tab, joins the queue.
            textModel.onBlockSaved = { url in
                viewModel.add([url])
                tab = .files
            }
        }
        // A cold launch delivers the action before this view exists; a running app, later.
        .onAppear(perform: performQuickAction)
        .onChange(of: quickActions.pending) { _ in performQuickAction() }
        .alert("Could Not Open", isPresented: Binding(get: { openProblem != nil }, set: { if !$0 { openProblem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(openProblem ?? "")
        }
    }

    private func performQuickAction() {
        guard let action = quickActions.take() else { return }
        switch action {
        case .encryptPhotos:
            tab = .files
            // Photos are added to the queue like picked files; a running batch keeps its queue.
            isPhotoPickerPresented = !viewModel.isProcessing
        case .encryptText:
            tab = .text
        }
    }

    /// A file tapped in Files or sent with "Open in ProEncrypter" joins the queue, like a picked one.
    private func receive(_ url: URL) {
        guard url.isFileURL else { return }
        tab = .files
        let result = imports.importCopies(of: [url])
        viewModel.add(result.copies)
        if !result.failures.isEmpty {
            openProblem = String(localized: "“\(url.lastPathComponent)” could not be read.")
        }
        // Files sent from another app arrive in Documents/Inbox; the private copy replaces them.
        // Only that folder: a file opened in place (iCloud Drive, a user's own "Inbox") is never touched.
        if url.deletingLastPathComponent().standardizedFileURL == PhoneFolders.inbox.standardizedFileURL {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
