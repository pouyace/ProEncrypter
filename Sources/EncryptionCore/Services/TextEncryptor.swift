import Foundation

/// Encrypts short texts into an armored block (see `TextArmor`) and decrypts pasted blocks.
///
/// The block is an ordinary `.pxenc` container — same KDF, AES-GCM records and tamper
/// detection as files — so it can also be saved as a file and decrypted by the main window.
/// Messages are always size-padded: otherwise the block's length would reveal the text's length,
/// which for short messages ("yes" / "no") can be the whole secret. Every message up to
/// `minimumPaddedLength` bytes gives a block of one length; longer ones are rounded like files.
/// The block can be written in any `BlockStyle`; decrypting recognises them all.
public struct TextEncryptor: Sendable {
    /// The name stored inside, used if the block is ever decrypted as a file.
    public static let containerFileName = "message.txt"
    /// 256 bytes: a few sentences, while a disguised "yes" stays a few hundred words or emoji.
    public static let minimumPaddedLength: UInt64 = 256

    private let encryptor: FileEncryptor
    private let decryptor: FileDecryptor

    public init(encryptor: FileEncryptor = FileEncryptor(), decryptor: FileDecryptor = FileDecryptor()) {
        self.encryptor = encryptor
        self.decryptor = decryptor
    }

    public func encrypt(_ text: String, password: String, style: BlockStyle = .block) throws -> String {
        guard !password.isEmpty else { throw EncryptionError.emptyPassword }
        var options = EncryptionOptions(hidesFileSize: true)
        options.minimumPaddedLength = Self.minimumPaddedLength
        return try withScratchDirectory { directory in
            let container = try encryptor.encrypt(
                source: DataByteSource(Data(text.utf8)),
                originalName: Self.containerFileName,
                into: directory,
                password: password,
                options: options,
                progress: nil
            )
            return style.encode(try Data(contentsOf: container))
        }
    }

    /// The pasted block was encrypted for a person's key (opened with My Key, not a password).
    /// Read from the clear header only; `false` for anything that is not a block.
    public static func isForRecipient(_ armoredText: String) -> Bool {
        guard let container = BlockStyle.container(in: armoredText) else { return false }
        return (try? EncryptedFileHeader(parsing: container))?.isForRecipient == true
    }

    /// Who sent a block encrypted for `identity`; see `IdentityKey.sender(of:)` — trust it only
    /// once the block has decrypted.
    public static func sender(of armoredText: String, for identity: IdentityKey) -> PublicKeyCard? {
        guard let container = BlockStyle.container(in: armoredText),
              let header = try? EncryptedFileHeader(parsing: container) else { return nil }
        return identity.sender(of: header)
    }

    /// Decrypts the block in `armoredText`, in any style. Text around a `block`-style block is
    /// ignored; a disguised block must be pasted on its own.
    public func decrypt(_ armoredText: String, password: String) throws -> String {
        guard let container = BlockStyle.container(in: armoredText) else { throw EncryptionError.noEncryptedText }
        return try withScratchDirectory { directory in
            let url = directory.appendingPathComponent("message.pxenc")
            try container.write(to: url)
            let content = try decryptor.decryptInMemory(fileAt: url, password: password)
            // A file copied as a text block (photo, PDF…) is not shown as text.
            guard content.fileName == Self.containerFileName else {
                throw EncryptionError.textBlockHoldsFile(name: content.fileName)
            }
            guard let text = String(data: content.data, encoding: .utf8) else {
                throw EncryptionError.corruptedFile
            }
            return text
        }
    }

    /// The engine streams through files; only ciphertext ever lands in this private folder,
    /// and it is removed before returning.
    private func withScratchDirectory<T>(_ body: (URL) throws -> T) throws -> T {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProEncrypter-text-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        defer { try? FileManager.default.removeItem(at: directory) }
        return try body(directory)
    }
}
