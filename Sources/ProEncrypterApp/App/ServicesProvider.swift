import AppKit

/// Answers the two Services menu entries declared in Info.plist (`NSServices`):
/// files selected in Finder join the queue, selected text opens the text sheet.
final class ServicesProvider: NSObject {
    private let files: FileOpenQueue
    private let texts: DeliveryQueue<String>

    init(files: FileOpenQueue, texts: DeliveryQueue<String>) {
        self.files = files
        self.texts = texts
    }

    // MARK: - Entry points named by NSMessage

    @objc func processFiles(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        if let message = receiveFiles(from: pasteboard) { error.pointee = message as NSString }
    }

    @objc func processText(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        if let message = receiveText(from: pasteboard) { error.pointee = message as NSString }
    }

    // MARK: - Testable core

    /// Returns an error message for the system to show, or `nil` on success.
    func receiveFiles(from pasteboard: NSPasteboard) -> String? {
        let urls = ServicePasteboard.fileURLs(from: pasteboard)
        guard !urls.isEmpty else { return String(localized: "No files were selected.") }
        files.enqueue(urls)
        NSApp?.activate(ignoringOtherApps: true)
        return nil
    }

    func receiveText(from pasteboard: NSPasteboard) -> String? {
        guard let text = ServicePasteboard.text(from: pasteboard) else {
            return String(localized: "No text was selected.")
        }
        texts.enqueue([text])
        NSApp?.activate(ignoringOtherApps: true)
        return nil
    }
}

/// Reads what a Services request carries.
enum ServicePasteboard {
    static func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return (objects as? [URL]) ?? []
    }

    /// The selected text, or `nil` if there is none worth handling.
    static func text(from pasteboard: NSPasteboard) -> String? {
        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }
}
