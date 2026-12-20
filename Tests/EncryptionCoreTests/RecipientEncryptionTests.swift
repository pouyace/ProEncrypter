import CryptoKit
import XCTest
@testable import EncryptionCore

/// Format v4: encrypting for a person's public key, opened only with their private key.
final class RecipientEncryptionTests: XCTestCase {
    private var folder: URL!
    private let sara = IdentityKey.generate()
    private let ali = IdentityKey.generate()
    private let placeholder = RecipientKeyDeriver.placeholderPassword

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("RecipientEncryptionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func encryptForSara(_ text: String = "meet at nine", options: EncryptionOptions = EncryptionOptions()) throws -> URL {
        let file = folder.appendingPathComponent("note-\(UUID().uuidString).txt")
        try Data(text.utf8).write(to: file)
        let encryptor = FileEncryptor(
            configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000),
            keyDeriver: try RecipientKeyDeriver(recipient: sara.publicCard)
        )
        return try encryptor.encrypt(fileAt: file, into: folder, password: placeholder, options: options)
    }

    func testOnlyTheRecipientOpensTheFile() throws {
        let encrypted = try encryptForSara()
        let header = try XCTUnwrap(EncryptedFileInspector.header(at: encrypted))
        XCTAssertEqual(header.version, EncryptedFileHeader.recipientVersion)
        XCTAssertTrue(header.isForRecipient)
        XCTAssertFalse(header.requiresKeyfile)

        let forSara = FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: sara))
        XCTAssertEqual(try forSara.decryptInMemory(fileAt: encrypted, password: placeholder).data, Data("meet at nine".utf8))
        XCTAssertNoThrow(try forSara.verify(fileAt: encrypted, password: placeholder))

        XCTAssertThrowsError(try FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: ali)).decryptInMemory(fileAt: encrypted, password: placeholder)) {
            XCTAssertEqual($0 as? EncryptionError, .notEncryptedForYou)
        }
        XCTAssertThrowsError(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "any password")) {
            XCTAssertEqual($0 as? EncryptionError, .encryptedForAPerson)
        }
    }

    func testEveryFileGetsItsOwnKeyEvenInOneBatch() throws {
        let deriver = try RecipientKeyDeriver(recipient: sara.publicCard)
        let first = deriver.newParameters(iterations: 1)
        let second = deriver.newParameters(iterations: 1)
        XCTAssertNotEqual(first.salt, second.salt)
        XCTAssertNotEqual(
            try deriver.deriveKey(from: placeholder, parameters: first).withUnsafeBytes { Data($0) },
            try deriver.deriveKey(from: placeholder, parameters: second).withUnsafeBytes { Data($0) }
        )
        XCTAssertNotEqual(
            try RecipientKeyDeriver(recipient: sara.publicCard).newParameters(iterations: 1).ephemeralPublicKey,
            first.ephemeralPublicKey,
            "A new sender key per batch"
        )
    }

    func testPaddingAndTamperingBehaveAsForPasswords() throws {
        let short = try encryptForSara("no", options: EncryptionOptions(hidesFileSize: true))
        let longer = try encryptForSara("yes, at nine", options: EncryptionOptions(hidesFileSize: true))
        XCTAssertEqual(try Data(contentsOf: short).count, try Data(contentsOf: longer).count)

        var bytes = try Data(contentsOf: short)
        bytes[EncryptedFileHeader.serializedLength + 3] ^= 0x01   // inside the sender key
        try bytes.write(to: short)
        XCTAssertThrowsError(try FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: sara)).decryptInMemory(fileAt: short, password: placeholder))
    }

    func testHeadersRoundTripAndRejectMismatches() throws {
        let deriver = try RecipientKeyDeriver(recipient: sara.publicCard)
        let header = EncryptedFileHeader.makeNew(parameters: deriver.newParameters(iterations: 1), chunkSize: 64, padded: false)
        let bytes = header.serialized()
        XCTAssertEqual(bytes.count, header.length)
        XCTAssertEqual(bytes.count, EncryptedFileHeader.serializedLength + 32)
        XCTAssertEqual(try EncryptedFileHeader(parsing: bytes), header)

        var wrongAlgorithm = bytes
        wrongAlgorithm[6] = KDFAlgorithm.pbkdf2SHA256.rawValue
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: wrongAlgorithm))
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: bytes.prefix(EncryptedFileHeader.serializedLength)), "Sender key missing")
    }

    func testRecipientFilesTravelAsTextBlocksToo() throws {
        let encrypted = try encryptForSara()
        let emoji = try TextArmor.block(forEncryptedFileAt: encrypted, style: .emoji)
        let saved = try TextArmor.saveBlock(emoji, into: folder, preferredName: "back.pxenc")
        XCTAssertEqual(try Data(contentsOf: saved), try Data(contentsOf: encrypted))
    }
}
