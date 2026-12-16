import EncryptionCore
import Foundation

/// The app's own visible folders on the iPhone.
enum PhoneFolders {
    /// Results, restored archives and new keyfiles. The Files app shows it under
    /// "On My iPhone › ProEncrypter"; its path changes when the app is updated, so it is never stored.
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Copies `file` into Documents under a free name ("a.pxenc", then "a 2.pxenc", …) and returns it.
    @discardableResult
    static func keepCopy(of file: URL) throws -> URL {
        let destination = UniqueFileNamer.availableURL(in: documents, preferredName: file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: destination)
        return destination
    }

    /// Where iOS puts files another app sent with "Open in ProEncrypter".
    static var inbox: URL {
        documents.appendingPathComponent("Inbox", isDirectory: true)
    }
}
