import EncryptionCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The queue: pick files or photos, type a password, run, then share or save the results.
struct PhoneFilesView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    let imports: ImportedFileStore

    /// What the one file picker of this screen is choosing for.
    private enum PickerPurpose {
        case queue, keyfile
    }

    @State private var isPickerPresented = false
    /// Kept after the picker closes: SwiftUI may reset `isPickerPresented` before the result arrives.
    @State private var pickerPurpose = PickerPurpose.queue
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var isLoadingPhotos = false
    @State private var importProblem: String?

    var body: some View {
        NavigationStack {
            List {
                if viewModel.items.isEmpty {
                    emptyState
                } else {
                    Section("Files") {
                        ForEach(viewModel.items) { item in
                            PhoneFileRow(item: item, isLoadingPreview: previewModel.loadingItemID == item.id)
                                .contentShape(Rectangle())
                                .onTapGesture { open(item) }
                                .swipeActions {
                                    if !viewModel.isProcessing {
                                        Button("Remove", role: .destructive) { viewModel.remove(item) }
                                    }
                                }
                        }
                    }
                    PhonePasswordSection(viewModel: viewModel, chooseKeyfile: { openPicker(for: .keyfile) })
                    runSection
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
            .onChange(of: photoSelection) { selection in loadPhotos(selection) }
            .sheet(item: $previewModel.preview) { preview in
                PhonePreviewView(model: previewModel, preview: preview)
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

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.shield")
                .font(.system(size: 56))
                .foregroundStyle(.indigo)
            Text("Encrypt photos, videos and documents")
                .font(.headline)
            Text("Add files with the + button. Encrypted files (.pxenc) are decrypted with their password.")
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
                if isLoadingPhotos { ProgressView() } else { Image(systemName: "plus") }
            }
            .disabled(viewModel.isProcessing || isLoadingPhotos)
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

    private func loadPhotos(_ selection: [PhotosPickerItem]) {
        guard !selection.isEmpty else { return }
        isLoadingPhotos = true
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
            isLoadingPhotos = false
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
            Text("\(item.operation == .encrypt ? String(localized: "Encrypt") : String(localized: "Decrypt")) · \(item.formattedSize)")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .processing(let progress):
            ProgressView(value: progress)
        case .completed(let output):
            Label(output.lastPathComponent, systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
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
