import AppKit
import UniformTypeIdentifiers

/// Hands a previewed file to Finder or Mail by file promise: the receiver picks where it goes
/// and the decrypted bytes are written straight there, never to a temporary file first.
final class PreviewFilePromise: NSObject, NSFilePromiseProviderDelegate {
    let fileName: String
    private let data: Data
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init(fileName: String, data: Data) {
        self.fileName = fileName
        self.data = data
    }

    /// The type the receiver is told to expect, from the file's extension.
    var fileType: String {
        (UTType(filenameExtension: (fileName as NSString).pathExtension) ?? .data).identifier
    }

    /// The drag item; the provider holds its delegate weakly, so keep this object alive while dragging.
    func makeProvider() -> NSFilePromiseProvider {
        NSFilePromiseProvider(fileType: fileType, delegate: self)
    }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        fileName
    }

    func filePromiseProvider(
        _ provider: NSFilePromiseProvider,
        writePromiseTo url: URL,
        completionHandler: @escaping (Error?) -> Void
    ) {
        do {
            try data.write(to: url, options: .atomic)
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }

    func operationQueue(for provider: NSFilePromiseProvider) -> OperationQueue {
        queue
    }
}
