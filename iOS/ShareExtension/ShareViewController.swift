import EncryptionCore
import SwiftUI
import UIKit

/// Entry point of "ProEncrypter" in other apps' share sheets.
///
/// Shared items are copied into the extension's own temporary folder and run through the same
/// `EncryptionViewModel` as the app (encrypting, or decrypting `.pxenc` files). Results are
/// written to a second temporary folder and leave through "Save to Files" or the share sheet; both
/// folders are deleted when the extension closes. No App Group is needed, so this also works with
/// a free Apple ID.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let imports = ImportedFileStore(directory: ShareViewController.temporaryFolder("ProEncrypter-Shared"))
    private let outputFolder = ShareViewController.temporaryFolder("ProEncrypter-Results")
    private let session = ShareSession()
    private var viewModel: EncryptionViewModel?

    override func viewDidLoad() {
        super.viewDidLoad()
        removeTemporaryFiles()
        try? FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        let preferences = PreferencesModel()
        preferences.preferences.outputDirectory = outputFolder
        let passwords = RememberedPasswords(vault: KeychainPasswordVault(requiresUserPresence: true))
        let viewModel = EncryptionViewModel(
            processor: FileProcessingService(passwords: passwords),
            preferencesModel: preferences,
            notifier: PhoneBatchNotifier()
        )
        self.viewModel = viewModel

        let root = ShareExtensionView(
            viewModel: viewModel,
            session: session,
            saveToFiles: { [weak self] urls in self?.saveToFiles(urls) },
            share: { [weak self] urls in self?.share(urls) },
            close: { [weak self] in self?.close() }
        )
        embed(UIHostingController(rootView: root))
        load(ShareItemLoader.providers(in: extensionContext))
    }

    private func load(_ providers: [NSItemProvider]) {
        Task { @MainActor in
            var copies: [URL] = []
            for (index, provider) in providers.enumerated() {
                do {
                    copies.append(try await ShareItemLoader.load(provider, into: imports))
                } catch {
                    session.unreadable.append(provider.suggestedName ?? String(localized: "Item \(index + 1)"))
                }
            }
            viewModel?.add(copies)
            session.isLoading = false
        }
    }

    private func saveToFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        present(UIDocumentPickerViewController(forExporting: urls, asCopy: true), animated: true)
    }

    private func share(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = view
        controller.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        present(controller, animated: true)
    }

    private func close() {
        viewModel?.cancel()
        removeTemporaryFiles()
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func removeTemporaryFiles() {
        imports.removeAll()
        try? FileManager.default.removeItem(at: outputFolder)
    }

    private func embed(_ child: UIViewController) {
        addChild(child)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(child.view)
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        child.didMove(toParent: self)
    }

    private static func temporaryFolder(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
    }
}

/// What the extension is doing besides the queue itself.
@MainActor
final class ShareSession: ObservableObject {
    /// Shared items are still being copied in.
    @Published var isLoading = true
    /// Names of items that could not be read.
    @Published var unreadable: [String] = []
}
