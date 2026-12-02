import AppKit
import EncryptionCore
import UniformTypeIdentifiers

/// A decrypted file prepared for display. Lives only in memory.
struct FilePreview: Identifiable {
    enum Content {
        case image(NSImage)
        case text(String)
        case unsupported(byteCount: Int)
    }

    let id = UUID()
    let fileName: String
    let content: Content

    init(fileName: String, data: Data) {
        self.fileName = fileName
        self.content = Self.classify(data, fileExtension: (fileName as NSString).pathExtension)
    }

    init(_ decrypted: DecryptedContent) {
        self.init(fileName: decrypted.fileName, data: decrypted.data)
    }

    /// Picks the richest representation the data supports.
    static func classify(_ data: Data, fileExtension: String) -> Content {
        // Archives hold many files; their raw bytes are not meaningful to show.
        if fileExtension.lowercased() == BundleArchive.fileExtension {
            return .unsupported(byteCount: data.count)
        }
        let type = UTType(filenameExtension: fileExtension)

        if type?.conforms(to: .image) == true, let image = NSImage(data: data) {
            return .image(image)
        }
        // Unknown extensions (nil or a "dyn.*" type) get the benefit of the doubt: show UTF-8 as text.
        let looksLikeText = type.map {
            $0.isDynamic || $0.conforms(to: .text) || $0.conforms(to: .sourceCode) || $0.conforms(to: .json)
        } ?? true
        if looksLikeText, let text = String(data: data, encoding: .utf8) {
            return .text(text)
        }
        return .unsupported(byteCount: data.count)
    }
}
