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
    /// Pasted text holds no complete ProEncrypter block, or the block is not valid base64.
    case noEncryptedText
    /// The file was locked with a keyfile and none was given.
    case keyfileRequired
    /// The chosen keyfile is empty or unreadable.
    case invalidKeyfile
    /// Listing or choosing entries was asked of a file that is not an archive.
    case notAnArchive
    /// None of the chosen paths exists in the archive.
    case noMatchingEntries
    /// Only one file can be streamed out of an archive at a time, and none was named.
    case archiveEntryRequired
    /// Only small encrypted files are turned into text blocks.
    case tooLargeForTextBlock(limit: UInt64)
    /// The pasted block is an encrypted file, not a message: it is saved as a file instead.
    case textBlockHoldsFile(name: String)
    /// Pasted text holds no valid `pxkey1:` public key (or a stored private key is damaged).
    case invalidPublicKey
    /// The file was encrypted for a person's key, and no key (only a password) was tried.
    case encryptedForAPerson
    /// The file was encrypted for a person, but not for this device's key.
    case notEncryptedForYou

    /// Messages are looked up in the host app's `Localizable.strings` (English is the key).
    public var errorDescription: String? {
        switch self {
        case .emptyPassword:
            return String(localized: "Please enter a password.")
        case .notAnEncryptedFile:
            return String(localized: "This file was not encrypted by ProEncrypter.")
        case .unsupportedVersion(let version):
            return String(localized: "This file uses format version \(Int(version)), which this app does not support yet.")
        case .corruptedFile:
            return String(localized: "The encrypted file is damaged or has been tampered with.")
        case .wrongPassword:
            return String(localized: "Wrong password (or the file is damaged).")
        case .keyDerivationFailed:
            return String(localized: "Could not derive an encryption key from the password.")
        case .invalidFileName:
            return String(localized: "The encrypted file contains an invalid file name.")
        case .keyfileRequired:
            return String(localized: "This file was locked with a keyfile. Choose the keyfile and try again.")
        case .invalidKeyfile:
            return String(localized: "The keyfile is empty or cannot be read.")
        case .notAnArchive:
            return String(localized: "This encrypted file is a single file, not an archive.")
        case .noMatchingEntries:
            return String(localized: "None of the chosen files or folders is in this archive.")
        case .archiveEntryRequired:
            return String(localized: "This encrypted file is an archive. Choose one file inside it.")
        case .noEncryptedText:
            return String(localized: "No complete encrypted text block was found. Paste everything from BEGIN to END.")
        case .encryptedForAPerson:
            return String(localized: "This file was encrypted for a person’s key, not with a password. It opens in ProEncrypter on their device.")
        case .notEncryptedForYou:
            return String(localized: "This file was encrypted for someone else’s key, so it cannot be opened here.")
        case .invalidPublicKey:
            return String(localized: "This is not a ProEncrypter key. Ask for the line that starts with pxkey1:")
        case .tooLargeForTextBlock(let limit):
            let size = ByteSize.format(Int64(clamping: limit))
            return String(localized: "This file is too large for a text block (limit \(size)). Share the .pxenc file instead.")
        case .textBlockHoldsFile(let name):
            return String(localized: "This block holds a file, “\(name)”, not a message. Save it as a file, then decrypt it.")
        case .tooLargeForPreview(let limit):
            let size = ByteSize.format(Int64(clamping: limit))
            return String(localized: "This file is too large to preview (limit \(size)). Decrypt it instead.")
        }
    }
}
