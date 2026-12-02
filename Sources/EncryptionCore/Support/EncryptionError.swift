import Foundation

/// Every failure the encryption engine can report, phrased for end users.
public enum EncryptionError: LocalizedError, Equatable, Sendable {
    case emptyPassword
    case notAnEncryptedFile
    case unsupportedVersion(UInt8)
    case corruptedFile
    case wrongPassword
    case keyDerivationFailed
    case invalidFileName
    case tooLargeForPreview(limit: UInt64)

    public var errorDescription: String? {
        switch self {
        case .emptyPassword:
            return "Please enter a password."
        case .notAnEncryptedFile:
            return "This file was not encrypted by ProEncrypter."
        case .unsupportedVersion(let version):
            return "This file uses format version \(version), which this app does not support yet."
        case .corruptedFile:
            return "The encrypted file is damaged or has been tampered with."
        case .wrongPassword:
            return "Wrong password (or the file is damaged)."
        case .keyDerivationFailed:
            return "Could not derive an encryption key from the password."
        case .invalidFileName:
            return "The encrypted file contains an invalid file name."
        case .tooLargeForPreview(let limit):
            let size = ByteCountFormatter.string(fromByteCount: Int64(limit), countStyle: .file)
            return "This file is too large to preview (limit \(size)). Decrypt it instead."
        }
    }
}
