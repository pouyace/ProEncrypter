import SwiftUI

/// Three tabs: the file queue, text blocks, and settings.
struct PhoneRootView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    @ObservedObject var textModel: TextEncryptionModel
    let imports: ImportedFileStore

    var body: some View {
        TabView {
            PhoneFilesView(viewModel: viewModel, previewModel: previewModel, imports: imports)
                .tabItem { Label("Files", systemImage: "lock.doc") }
            PhoneTextView(model: textModel)
                .tabItem { Label("Text", systemImage: "text.bubble") }
            PhoneSettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.indigo)
    }
}
