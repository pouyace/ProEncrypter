#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import AVFoundation
import EncryptionCore
import PDFKit
import UniformTypeIdentifiers

/// A decrypted file prepared for display. Lives only in memory.
struct FilePreview: Identifiable {
    enum Content {
        case image(PlatformImage)
        /// Parsed from memory by PDFKit; never written out.
        case pdf(PDFDocument)
        /// Played from memory; the player is created here so unplayable data falls through.
        case audio(AVAudioPlayer)
        /// Streamed to AVFoundation from memory by a resource loader.
        case video(InMemoryVideo)
        /// The files inside an archive; chosen ones can be restored from the sheet.
        case archive([ArchiveEntry])
        case text(String)
        case unsupported(byteCount: Int)
    }

    let id = UUID()
    let fileName: String
    let content: Content
    /// The decrypted bytes, kept so "Save As…" writes exactly what is shown; `nil` for an archive list.
    let data: Data?

    init(fileName: String, data: Data) {
        self.init(fileName: fileName, content: Self.classify(data, fileExtension: (fileName as NSString).pathExtension), data: data)
    }

    init(_ decrypted: DecryptedContent) {
        self.init(fileName: decrypted.fileName, data: decrypted.data)
    }

    init(_ content: PreviewContent) {
        switch content {
        case .file(let decrypted):
            self.init(decrypted)
        case .archive(let name, let entries):
            self.init(fileName: name, content: .archive(entries), data: nil)
        }
    }

    private init(fileName: String, content: Content, data: Data?) {
        self.fileName = fileName
        self.content = content
        self.data = data
    }

    /// Picks the richest representation the data supports.
    static func classify(_ data: Data, fileExtension: String) -> Content {
        // Archives hold many files; their raw bytes are not meaningful to show.
        if fileExtension.lowercased() == BundleArchive.fileExtension {
            return .unsupported(byteCount: data.count)
        }
        let type = UTType(filenameExtension: fileExtension)

        if type?.conforms(to: .image) == true, let image = PlatformImage(data: data) {
            return .image(image)
        }
        if type?.conforms(to: .pdf) == true || data.starts(with: Self.pdfSignature),
           let document = PDFDocument(data: data), document.pageCount > 0 {
            return .pdf(document)
        }
        if type?.conforms(to: .audio) == true, let player = try? AVAudioPlayer(data: data) {
            return .audio(player)
        }
        if let video = InMemoryVideo(data: data, fileExtension: fileExtension) {
            return .video(video)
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

    /// "%PDF-": a PDF whose name was hidden or lost its extension is still recognised.
    private static let pdfSignature = Data("%PDF-".utf8)
}
