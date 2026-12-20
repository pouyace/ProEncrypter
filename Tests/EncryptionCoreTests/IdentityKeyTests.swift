import CryptoKit
import XCTest
@testable import EncryptionCore

final class IdentityKeyTests: XCTestCase {
    func testTheCardIsOneShortLineThatReadsBack() throws {
        let card = IdentityKey.generate().publicCard
        XCTAssertTrue(card.text.hasPrefix(PublicKeyCard.prefix))
        XCTAssertEqual(card.text.count, PublicKeyCard.prefix.count + 43)
        XCTAssertFalse(card.text.contains { $0 == "+" || $0 == "/" || $0 == "=" || $0.isWhitespace }, "Survives links and chats")
        XCTAssertEqual(try PublicKeyCard(text: card.text), card)
        XCTAssertEqual(try PublicKeyCard(text: "Hi! My ProEncrypter key: " + card.text + " — thanks"), card, "Found inside a message")
    }

    func testASavedKeyRestoresTheSameIdentity() throws {
        let key = IdentityKey.generate()
        let restored = try IdentityKey(rawRepresentation: key.rawRepresentation)
        XCTAssertEqual(restored.publicCard, key.publicCard)
        XCTAssertNotEqual(IdentityKey.generate().publicCard, key.publicCard, "Every key is new")
        XCTAssertThrowsError(try IdentityKey(rawRepresentation: Data([1, 2, 3])))
    }

    func testFingerprintsAreFiveGroupsAndDifferPerKey() {
        let card = IdentityKey.generate().publicCard
        let groups = card.fingerprint.split(separator: " ")
        XCTAssertEqual(groups.count, 5)
        XCTAssertTrue(groups.allSatisfy { $0.count == 4 && $0.allSatisfy(\.isHexDigit) })
        XCTAssertEqual(card.fingerprint, card.fingerprint)
        XCTAssertNotEqual(card.fingerprint, IdentityKey.generate().publicCard.fingerprint)
    }

    func testBrokenKeysAreRejected() {
        let card = IdentityKey.generate().publicCard
        for broken in ["", "hello", PublicKeyCard.prefix, String(card.text.dropLast(5)), PublicKeyCard.prefix + "!!!!"] {
            XCTAssertThrowsError(try PublicKeyCard(text: broken), broken) {
                XCTAssertEqual($0 as? EncryptionError, .invalidPublicKey)
            }
        }
    }
}
