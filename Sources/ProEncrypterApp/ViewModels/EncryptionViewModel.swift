import EncryptionCore
import Foundation

/// Drives the main window: the file queue, the password, and the processing run.
@MainActor
final class EncryptionViewModel: ObservableObject {
    @Published private(set) var items: [FileItem] = []
    @Published private(set) var isProcessing = false
    @Published var password = ""
    @Published var confirmation = ""

    private let processor: FileProcessing
    private let preferencesModel: PreferencesModel
    private var runTask: Task<Void, Never>?

    init(processor: FileProcessing = FileProcessingService(), preferencesModel: PreferencesModel) {
        self.processor = processor
        self.preferencesModel = preferencesModel
    }

    // MARK: - Derived state

    var pendingItems: [FileItem] { items.filter { $0.status == .pending } }
    var hasFinishedItems: Bool { items.contains { $0.status.isFinished } }

    var passwordStrength: PasswordStrength { PasswordStrength.evaluate(password) }

    /// Confirmation is only required when something will be encrypted — a typo there would lock the file forever.
    var requiresConfirmation: Bool { pendingItems.contains { $0.operation == .encrypt } }
    var passwordsMatch: Bool { password == confirmation }
    var showsMismatchWarning: Bool { requiresConfirmation && !confirmation.isEmpty && !passwordsMatch }

    var canStart: Bool {
        !isProcessing
            && !pendingItems.isEmpty
            && !password.isEmpty
            && (!requiresConfirmation || passwordsMatch)
    }

    var actionTitle: String {
        let pending = pendingItems
        let encryptCount = pending.filter { $0.operation == .encrypt }.count
        let decryptCount = pending.count - encryptCount
        switch (encryptCount, decryptCount) {
        case (0, 0): return "Add files to begin"
        case (_, 0): return "Encrypt \(Self.fileCount(encryptCount))"
        case (0, _): return "Decrypt \(Self.fileCount(decryptCount))"
        default: return "Process \(Self.fileCount(pending.count))"
        }
    }

    var overallProgress: Double {
        let active = items.filter { $0.status != .pending || isProcessing }
        guard !active.isEmpty else { return 0 }
        let total = active.reduce(0.0) { sum, item in
            switch item.status {
            case .processing(let progress): return sum + progress
            case .completed, .failed, .cancelled: return sum + 1
            case .pending: return sum
            }
        }
        return total / Double(active.count)
    }

    // MARK: - Queue management

    func add(_ urls: [URL]) {
        let known = Set(items.map(\.url))
        let newItems = processor.expandSelection(urls)
            .filter { !known.contains($0) }
            .map { url in
                FileItem(url: url, operation: processor.operation(for: url), byteCount: Self.size(of: url))
            }
        items.append(contentsOf: newItems)
    }

    func remove(_ item: FileItem) {
        guard !isProcessing || item.status.isFinished else { return }
        items.removeAll { $0.id == item.id }
    }

    func clearFinished() {
        items.removeAll { $0.status.isFinished }
    }

    func removeAll() {
        guard !isProcessing else { return }
        items.removeAll()
    }

    // MARK: - Password

    /// Fills both fields with a fresh strong password and returns it so the view can copy it.
    @discardableResult
    func generatePassword() -> String {
        let generated = PasswordGenerator.generate()
        password = generated
        confirmation = generated
        return generated
    }

    // MARK: - Processing

    /// Starts processing every pending file. The returned task lets callers (and tests) await the run.
    @discardableResult
    func start() -> Task<Void, Never>? {
        guard canStart else { return nil }
        let task = Task { await processPendingItems() }
        runTask = task
        return task
    }

    func cancel() {
        runTask?.cancel()
    }

    private func processPendingItems() async {
        isProcessing = true
        defer {
            isProcessing = false
            runTask = nil
        }

        let preferences = preferencesModel.preferences
        let settings = ProcessingSettings(
            password: password,
            outputDirectory: preferences.outputDirectory,
            encryptionOptions: EncryptionOptions(
                hidesFileName: preferences.hidesFileNames,
                removesOriginal: preferences.removesOriginals
            ),
            securityLevel: preferences.securityLevel
        )
        for item in pendingItems {
            if Task.isCancelled {
                updateStatus(of: item.id, to: .cancelled)
                continue
            }
            updateStatus(of: item.id, to: .processing(progress: 0))
            do {
                let output = try await processor.process(
                    item.url,
                    operation: item.operation,
                    settings: settings,
                    progress: { [weak self] value in
                        Task { @MainActor in self?.updateProgress(of: item.id, to: value) }
                    }
                )
                updateStatus(of: item.id, to: .completed(output: output))
            } catch is CancellationError {
                updateStatus(of: item.id, to: .cancelled)
            } catch {
                updateStatus(of: item.id, to: .failed(message: error.localizedDescription))
            }
        }
        if !items.contains(where: { $0.status == .pending }) {
            confirmation = ""
        }
    }

    private func updateProgress(of id: FileItem.ID, to value: Double) {
        // Late progress callbacks must not overwrite a finished state.
        guard let index = items.firstIndex(where: { $0.id == id }),
              case .processing = items[index].status else { return }
        items[index].status = .processing(progress: value)
    }

    private func updateStatus(of id: FileItem.ID, to status: FileItem.Status) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].status = status
    }

    // MARK: - Helpers

    private static func fileCount(_ count: Int) -> String {
        count == 1 ? "1 File" : "\(count) Files"
    }

    private static func size(of url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
}
