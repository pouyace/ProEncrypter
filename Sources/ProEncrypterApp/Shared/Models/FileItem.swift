import EncryptionCore
import Foundation
import UniformTypeIdentifiers

/// A file queued in the window, together with what will happen to it.
struct FileItem: Identifiable, Equatable {
    enum Operation: Equatable {
        case encrypt
        case decrypt
    }

    enum Status: Equatable {
        case pending
        case processing(progress: Double)
        case completed(output: URL)
        case failed(message: String)
        case cancelled

        var isFinished: Bool {
            switch self {
            case .completed, .failed, .cancelled: return true
            case .pending, .processing: return false
            }
        }

        /// The file written by a successful run.
        var output: URL? {
            if case .completed(let output) = self { return output }
            return nil
        }
    }

    let id = UUID()
    let url: URL
    let operation: Operation
    let byteCount: Int64
    var status: Status = .pending
    /// Its password is saved in the Keychain, so it can be decrypted without typing one.
    var hasRememberedPassword = false
    /// Key-derivation strength of an encrypted file, from its header.
    var securityLevel: SecurityLevel?
    /// Opening it needs a keyfile besides the password.
    var requiresKeyfile = false
    /// Sealed for a person's key: opens with "My Key", no password.
    var isForRecipient = false
    /// Set once a file sent to My Key has opened: who sent it.
    var sender: MessageSender?
    /// The keyfile that opened it in this session (verify, preview, password change).
    /// Only the name, only in memory, and forgotten by the password auto-clear.
    var openingKeyfileName: String?

    var name: String { url.lastPathComponent }

    var formattedSize: String {
        ByteSize.format(byteCount)
    }

    var category: FileCategory {
        operation == .decrypt ? .encrypted : FileCategory(url: url)
    }

    /// Encrypted with a weaker key derivation than `level` — worth an upgrade.
    func isWeaker(than level: SecurityLevel) -> Bool {
        securityLevel.map { $0 < level } ?? false
    }

    /// Copies what inspection found; only encrypted files carry these details.
    mutating func apply(_ inspection: FileInspection) {
        let isEncrypted = operation == .decrypt
        hasRememberedPassword = isEncrypted && inspection.hasRememberedPassword
        securityLevel = isEncrypted ? inspection.securityLevel : nil
        requiresKeyfile = isEncrypted && inspection.requiresKeyfile
        isForRecipient = isEncrypted && inspection.isForRecipient
        if !requiresKeyfile { openingKeyfileName = nil }
    }
}

/// Broad kind of file, used for icons and colours.
enum FileCategory {
    case image, movie, audio, text, archive, encrypted, other

    init(url: URL) {
        guard let type = UTType(filenameExtension: url.pathExtension) else {
            self = .other
            return
        }
        switch true {
        case type.conforms(to: .image): self = .image
        case type.conforms(to: .audiovisualContent) && !type.conforms(to: .audio): self = .movie
        case type.conforms(to: .audio): self = .audio
        case type.conforms(to: .text), type.conforms(to: .pdf): self = .text
        case type.conforms(to: .archive): self = .archive
        default: self = .other
        }
    }
}
