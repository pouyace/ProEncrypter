import EncryptionCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The queue: pick files or photos, type a password, run, then share or save the results.
struct PhoneFilesView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    @ObservedObject var changePasswordModel: ChangePasswordModel
    let imports: ImportedFileStore
    /// Also opened by the "Encrypt Photos" Home Screen quick action.
    @Binding var isPhotoPickerPresented: Bool

    /// What the one file picker of this screen is choosing for.
    private enum PickerPurpose {
        case queue, keyfile
    }

    @State private var isPickerPresented = false
    /// Kept after the picker closes: SwiftUI may reset `isPickerPresented` before the result arrives.
    @State private var pickerPurpose = PickerPurpose.queue
    @State private var photoSelection: [PhotosPickerItem] = []
    /// Photos or dropped files are being copied in.
    @State private var isImporting = false
    @State private var isDropTargeted = false
    @State private var importProblem: String?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            content
                // Files dragged from another app (iPad multitasking, or within the app).
                .onDrop(of: [.item], isTargeted: $isDropTargeted, perform: receiveDrop)
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(Color.indigo, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                            .padding(8)
                            .allowsHitTesting(false)
                    }
                }
                .navigationTitle("ProEncrypter")
                .toolbar { toolbar }
                .fileImporter(
                    isPresented: $isPickerPresented,
                    allowedContentTypes: [.item],
                    allowsMultipleSelection: pickerPurpose == .queue
                ) { result in
                    switch (result, pickerPurpose) {
                    case (.success(let urls), .keyfile):
                        if let url = urls.first { viewModel.useKeyfile(at: url) }
                    case (.success(let urls), _):
                        add(imports.importCopies(of: urls))
                    case (.failure(let error), _):
                        importProblem = error.localizedDescription
                    }
                }
                .photosPicker(isPresented: $isPhotoPickerPresented, selection: $photoSelection, matching: .any(of: [.images, .videos]))
                .onChange(of: photoSelection) { selection in loadPhotos(selection) }
                .sheet(item: $previewModel.preview) { preview in
                    PhonePreviewView(model: previewModel, preview: preview)
                }
                .sheet(isPresented: Binding(get: { changePasswordModel.isPresented }, set: { if !$0 { changePasswordModel.dismiss() } })) {
                    PhoneChangePasswordView(model: changePasswordModel)
                }
                .alert(
                    viewModel.verification?.title ?? "",
                    isPresented: Binding(get: { viewModel.verification != nil }, set: { if !$0 { viewModel.verification = nil } }),
                    presenting: viewModel.verification
                ) { _ in
                    Button("OK", role: .cancel) {}
                } message: { report in
                    Text(verbatim: report.message)
                }
                .alert("Could Not Add", isPresented: problemBinding(for: $importProblem)) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(importProblem ?? "")
                }
                .alert("Could Not Preview", isPresented: problemBinding(for: $previewModel.errorMessage)) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(previewModel.errorMessage ?? "")
                }
        }
    }

    /// One list on the iPhone; on the iPad (or a wide window) the files and the password panel
    /// sit side by side, so the list stays in view while typing.
    @ViewBuilder
    private var content: some View {
        if viewModel.items.isEmpty {
            List { emptyState }
        } else if sizeClass == .regular {
            HStack(spacing: 0) {
                List { filesSection }
                Divider()
                List { controls }
                    .frame(width: 380)
            }
        } else {
            List {
                filesSection
                controls
            }
        }
    }

    private var filesSection: some View {
        Section("Files") {
            ForEach(viewModel.items) { item in
                PhoneFileRow(item: item, isLoadingPreview: previewModel.loadingItemID == item.id)
                    .contentShape(Rectangle())
                    .onTapGesture { open(item) }
                    .swipeActions {
                        if !viewModel.isProcessing {
                            Button("Remove", role: .destructive) { viewModel.remove(item) }
                        }
                        if isChangeable(item) {
                            Button { beginChange(item) } label: { Label("Change Password…", systemImage: "key.horizontal") }
                                .tint(.indigo)
                        }
                        if viewModel.canVerify(item) {
                            Button { viewModel.verify(item) } label: { Label("Verify", systemImage: "checkmark.shield") }
                                .tint(.teal)
                        }
                    }
                    .contextMenu {
                        if viewModel.canCopyAsTextBlock(item) {
                            // Ciphertext: an ordinary copy, not the expiring private one.
                            Button { if let block = viewModel.textBlock(for: item) { UIPasteboard.general.string = block } } label: {
                                Label("Copy as Text Block", systemImage: "doc.on.clipboard")
                            }
                        }
                        if viewModel.canVerify(item) {
                            Button { viewModel.verify(item) } label: { Label("Verify Integrity", systemImage: "checkmark.shield") }
                        }
                        if isChangeable(item) {
                            Button { beginChange(item) } label: { Label("Change Password…", systemImage: "key.horizontal") }
                        }
                        if !viewModel.isProcessing {
                            Button(role: .destructive) { viewModel.remove(item) } label: { Label("Remove", systemImage: "trash") }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        PhonePasswordSection(viewModel: viewModel, chooseKeyfile: { openPicker(for: .keyfile) })
        runSection
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.shield")
                .font(.system(size: 56))
                .foregroundStyle(.indigo)
            Text("Encrypt photos, videos and documents")
                .font(.headline)
            Text("Add files with the + button, or drop them here. Encrypted files (.pxenc) are decrypted with their password.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .listRowBackground(Color.clear)
    }

    private var runSection: some View {
        Section {
            if viewModel.isProcessing {
                ProgressView(value: viewModel.overallProgress)
                Button("Cancel", role: .destructive) { viewModel.cancel() }
            } else {
                Button {
                    viewModel.start()
                } label: {
                    Label(viewModel.actionTitle, systemImage: "bolt.shield")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!viewModel.canStart)
            }
            if !finishedOutputs.isEmpty {
                Button {
                    ShareSheet.present(finishedOutputs)
                } label: {
                    Label("Share or Save Results", systemImage: "square.and.arrow.up")
                }
            }
        } footer: {
            Text("Results are also kept in Files › On My iPhone › ProEncrypter.")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button { openPicker(for: .queue) } label: { Label("Choose Files", systemImage: "folder") }
                PhotosPicker(selection: $photoSelection, matching: .any(of: [.images, .videos])) {
                    Label("Photos & Videos", systemImage: "photo.on.rectangle")
                }
            } label: {
                if isImporting { ProgressView() } else { Image(systemName: "plus") }
            }
            .disabled(viewModel.isProcessing || isImporting)
            .accessibilityLabel("Add Files")
        }
        ToolbarItem(placement: .secondaryAction) {
            Button("Clear Finished") { viewModel.clearFinished() }
                .disabled(!viewModel.hasFinishedItems || viewModel.isProcessing)
        }
        ToolbarItem(placement: .secondaryAction) {
            Button("Remove All", role: .destructive) {
                viewModel.removeAll()
                imports.removeAll()
            }
            .disabled(viewModel.items.isEmpty || viewModel.isProcessing)
        }
    }

    /// An encrypted file waiting in the queue, while nothing else runs.
    private func isChangeable(_ item: FileItem) -> Bool {
        item.operation == .decrypt && item.status == .pending && !viewModel.isProcessing
    }

    private func beginChange(_ item: FileItem) {
        changePasswordModel.begin(item, keyfile: viewModel.keyfile?.keyfile)
    }

    private func openPicker(for purpose: PickerPurpose) {
        pickerPurpose = purpose
        isPickerPresented = true
    }

    private var finishedOutputs: [URL] {
        viewModel.items.compactMap(\.status.output)
    }

    /// Encrypted files open a preview; finished ones offer their result.
    private func open(_ item: FileItem) {
        if let output = item.status.output {
            ShareSheet.present([output])
        } else if previewModel.canPreview(item, password: viewModel.password) {
            previewModel.show(item, password: viewModel.password, keyfile: viewModel.keyfile?.keyfile)
        }
    }

    private func add(_ result: ImportedFileStore.Result) {
        viewModel.add(result.copies)
        if !result.failures.isEmpty {
            importProblem = String(localized: "These files could not be read: \(result.failures.joined(separator: ", "))")
        }
    }

    private func receiveDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty, !viewModel.isProcessing, !isImporting else { return false }
        isImporting = true
        Task {
            add(await ShareItemLoader.loadAll(providers, into: imports))
            isImporting = false
        }
        return true
    }

    private func loadPhotos(_ selection: [PhotosPickerItem]) {
        guard !selection.isEmpty else { return }
        isImporting = true
        Task {
            var result = ImportedFileStore.Result()
            for (index, item) in selection.enumerated() {
                if let picked = try? await item.loadTransferable(type: PickedMedia.self) {
                    result.copies.append(picked.url)
                } else {
                    result.failures.append(String(localized: "Item \(index + 1)"))
                }
            }
            add(result)
            photoSelection = []
            isImporting = false
        }
    }

    private func problemBinding(for message: Binding<String?>) -> Binding<Bool> {
        Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
    }
}

/// A photo or video from the library, copied into the app's private import folder.
private struct PickedMedia: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        // The received file is deleted once this returns, so it is copied straight away.
        FileRepresentation(importedContentType: .item) { received in
            PickedMedia(url: try ImportedFileStore().importCopy(of: received.file))
        }
    }
}
