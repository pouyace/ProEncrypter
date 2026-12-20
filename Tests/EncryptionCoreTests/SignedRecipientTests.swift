import CryptoKit
import XCTest
@testable import EncryptionCore

/// Format v5: encrypted for a person *and* proving who sent it.
final class SignedRecipientTests: XCTestCase {
    private var folder: URL!
    private let sara = IdentityKey.generate()
    private let ali = IdentityKey.generate()
    private let mallory = IdentityKey.generate()
    private let placeholder = RecipientKeyDeriver.placeholderPassword

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("SignedRecipientTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func encrypt(from sender: IdentityKey, to recipient: IdentityKey, text: String = "meet at nine") throws -> URL {
        let file = folder.appendingPathComponent("note-\(UUID().uuidString).txt")
        try Data(text.utf8).write(to: file)
        let encryptor = FileEncryptor(
            configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000),
            keyDeriver: try RecipientKeyDeriver(recipient: recipient.publicCard, sender: sender)
        )
        return try encryptor.encrypt(fileAt: file, into: folder, password: placeholder, options: EncryptionOptions())
    }

    func testTheRecipientOpensItAndLearnsTheSender() throws {
        let encrypted = try encrypt(from: ali, to: sara)
        let header = try XCTUnwrap(EncryptedFileInspector.header(at: encrypted))
        XCTAssertEqual(header.version, EncryptedFileHeader.signedRecipientVersion)
        XCTAssertTrue(header.isForRecipient)

        let content = try FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: sara)).decryptInMemory(fileAt: encrypted, password: placeholder)
        XCTAssertEqual(content.data, Data("meet at nine".utf8))
        XCTAssertEqual(sara.sender(of: header), ali.publicCard)
    }

    func testTheSenderIsHiddenFromEveryoneElse() throws {
        let encrypted = try encrypt(from: ali, to: sara)
        let header = try XCTUnwrap(EncryptedFileInspector.header(at: encrypted))
        XCTAssertNil(mallory.sender(of: header))
        XCTAssertFalse(try Data(contentsOf: encrypted).range(of: ali.publicCard.rawKey) != nil, "the sender key is not in the clear")
        XCTAssertThrowsError(try FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: mallory)).decryptInMemory(fileAt: encrypted, password: placeholder)) {
            XCTAssertEqual($0 as? EncryptionError, .notEncryptedForYou)
        }
    }

    /// Mallory knows Ali's public key and can seal it as the "sender", but without Ali's private
    /// key cannot compute the key Sara derives, so the forgery does not open.
    func testAForgedSenderDoesNotOpen() throws {
        let file = folder.appendingPathComponent("forged.txt")
        try Data("trust me".utf8).write(to: file)
        let forger = ForgingDeriver(recipient: sara.publicCard, claimedSender: ali.publicCard, realSender: mallory)
        let forged = try FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000), keyDeriver: forger)
            .encrypt(fileAt: file, into: folder, password: placeholder, options: EncryptionOptions())
        let header = try XCTUnwrap(EncryptedFileInspector.header(at: forged))
        XCTAssertEqual(sara.sender(of: header), ali.publicCard, "the claim reads fine on its own…")
        XCTAssertThrowsError(try FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: sara)).decryptInMemory(fileAt: forged, password: placeholder))
    }

    func testTamperingWithTheSealedSenderIsDetected() throws {
        let encrypted = try encrypt(from: ali, to: sara)
        var bytes = try Data(contentsOf: encrypted)
        bytes[EncryptedFileHeader.serializedLength + EncryptedFileHeader.ephemeralKeyLength + 20] ^= 0x01
        try bytes.write(to: encrypted)
        XCTAssertThrowsError(try FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: sara)).decryptInMemory(fileAt: encrypted, password: placeholder))
    }

    func testHeadersRoundTripAndUnsignedFilesHaveNoSender() throws {
        let deriver = try RecipientKeyDeriver(recipient: sara.publicCard, sender: ali)
        let header = EncryptedFileHeader.makeNew(parameters: deriver.newParameters(iterations: 1), chunkSize: 64, padded: false)
        let bytes = header.serialized()
        XCTAssertEqual(bytes.count, header.length)
        XCTAssertEqual(bytes.count, EncryptedFileHeader.serializedLength + 32 + 60)
        XCTAssertEqual(try EncryptedFileHeader(parsing: bytes), header)
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: bytes.prefix(EncryptedFileHeader.serializedLength + 32)))

        var asV4 = bytes
        asV4[5] = EncryptedFileHeader.recipientVersion
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: asV4), "v4 must not carry the signed algorithm")

        let v4 = EncryptedFileHeader.makeNew(
            parameters: try RecipientKeyDeriver(recipient: sara.publicCard).newParameters(iterations: 1), chunkSize: 64, padded: false
        )
        XCTAssertNil(sara.sender(of: v4))
    }

    func testTextMessagesCarryTheSenderToo() throws {
        let encryptor = TextEncryptor(
            encryptor: FileEncryptor(keyDeriver: try RecipientKeyDeriver(recipient: sara.publicCard, sender: ali)),
            decryptor: FileDecryptor(keyDeriver: IdentityKeyDeriver(identity: sara))
        )
        let block = try encryptor.encrypt("hi Sara", password: placeholder, style: .words)
        XCTAssertEqual(try encryptor.decrypt(block, password: placeholder), "hi Sara")
        XCTAssertEqual(TextEncryptor.sender(of: block, for: sara), ali.publicCard)
        XCTAssertNil(TextEncryptor.sender(of: block, for: mallory))
    }
}

/// Seals `claimedSender` in the header but agrees with `realSender`'s key: what an attacker
/// holding only the claimed sender's public key could do.
private struct ForgingDeriver: KeyDeriving {
    let recipient: PublicKeyCard
    let claimedSender: PublicKeyCard
    let realSender: IdentityKey
    private let ephemeralKey = Curve25519.KeyAgreement.PrivateKey()

    init(recipient: PublicKeyCard, claimedSender: PublicKeyCard, realSender: IdentityKey) {
        self.recipient = recipient
        self.claimedSender = claimedSender
        self.realSender = realSender
    }

    var algorithm: KDFAlgorithm { .x25519SignedRecipient }

    private var recipientKey: Curve25519.KeyAgreement.PublicKey {
        try! Curve25519.KeyAgreement.PublicKey(rawRepresentation: recipient.rawKey)
    }

    func newParameters(iterations: UInt32) -> KeyDerivationParameters {
        let salt = SecureRandom.bytes(count: KeyDerivationParameters.saltLength)
        let ephemeral = ephemeralKey.publicKey.rawRepresentation
        let sealed = try! RecipientKeyAgreement.sealSender(
            claimedSender.rawKey,
            shared: ephemeralKey.sharedSecretFromKeyAgreement(with: recipientKey),
            salt: salt, ephemeral: ephemeral, recipient: recipient.rawKey
        )
        return KeyDerivationParameters(
            algorithm: .x25519SignedRecipient, iterations: 1, salt: salt,
            ephemeralPublicKey: ephemeral, sealedSender: sealed
        )
    }

    func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        try RecipientKeyAgreement.signedFileKey(
            ephemeralShared: ephemeralKey.sharedSecretFromKeyAgreement(with: recipientKey),
            senderShared: realSender.sharedSecret(with: recipientKey),
            parameters: parameters,
            recipient: recipient.rawKey,
            sender: claimedSender.rawKey
        )
    }
}
