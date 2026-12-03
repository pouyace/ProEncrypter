import XCTest
@testable import EncryptionCore

final class TextArmorTests: XCTestCase {
    func testWrapsInMarkedLinesOfLimitedLength() {
        let armored = TextArmor.wrap(Data(repeating: 0xAB, count: 200))
        let lines = armored.components(separatedBy: "\n")
        XCTAssertEqual(lines.first, TextArmor.beginMarker)
        XCTAssertEqual(lines.last, TextArmor.endMarker)
        XCTAssertTrue(lines.dropFirst().dropLast().allSatisfy { $0.count <= 64 })
    }

    func testUnwrapToleratesSurroundingTextAndMangledWhitespace() throws {
        let data = Data((0..<300).map { UInt8($0 % 256) })
        let mangled = "Hi! Here it is:\r\n\r\n    "
            + TextArmor.wrap(data).replacingOccurrences(of: "\n", with: "\r\n  ")
            + "\r\n\r\nCheers"
        XCTAssertEqual(try TextArmor.unwrap(mangled), data)
    }

    func testIncompleteOrInvalidBlocksAreRejected() {
        let armored = TextArmor.wrap(Data(repeating: 1, count: 50))
        for broken in [
            "just some text",
            String(armored.dropLast(TextArmor.endMarker.count)),                 // END missing
            TextArmor.beginMarker + "\n!!not base64!!\n" + TextArmor.endMarker,
            TextArmor.beginMarker + "\n" + TextArmor.endMarker
        ] {
            XCTAssertThrowsError(try TextArmor.unwrap(broken)) {
                XCTAssertEqual($0 as? EncryptionError, .noEncryptedText)
            }
        }
    }
}

final class TextEncryptorTests: XCTestCase {
    private let texts = TextEncryptor(
        encryptor: FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000))
    )

    func testRoundTripKeepsTheExactText() throws {
        for text in ["", "yes", "سلام دنیا 🌍\nline two\ttab", String(repeating: "long message ", count: 500)] {
            let armored = try texts.encrypt(text, password: "pw")
            XCTAssertTrue(TextArmor.containsBlock(armored))
            XCTAssertEqual(try texts.decrypt(armored, password: "pw"), text)
        }
    }

    func testBlockRevealsNeitherTheTextNorItsLength() throws {
        let short = try texts.encrypt("no", password: "pw")
        let longer = try texts.encrypt("TOP SECRET: meet at nine", password: "pw")
        XCTAssertNil(try TextArmor.unwrap(longer).range(of: Data("TOP SECRET".utf8)))
        XCTAssertFalse(longer.contains(Data("TOP SECRET".utf8).base64EncodedString().prefix(12)))
        XCTAssertEqual(short.count, longer.count, "Short messages share one padded size")
    }

    func testWrongPasswordAndTamperingAreDetected() throws {
        let armored = try texts.encrypt("meet at nine", password: "right")
        XCTAssertThrowsError(try texts.decrypt(armored, password: "wrong")) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword)
        }

        var bytes = try TextArmor.unwrap(armored)
        bytes[bytes.count - 5] ^= 0x01
        XCTAssertThrowsError(try texts.decrypt(TextArmor.wrap(bytes), password: "right")) {
            XCTAssertEqual($0 as? EncryptionError, .corruptedFile)
        }
    }

    func testEmptyPasswordIsRefused() {
        XCTAssertThrowsError(try texts.encrypt("x", password: "")) {
            XCTAssertEqual($0 as? EncryptionError, .emptyPassword)
        }
    }

    func testScratchFilesAreRemoved() throws {
        let temp = FileManager.default.temporaryDirectory
        func scratch() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: temp.path).filter { $0.hasPrefix("ProEncrypter-text-") }
        }
        let before = try scratch()
        _ = try texts.decrypt(try texts.encrypt("bye", password: "pw"), password: "pw")
        XCTAssertEqual(try scratch(), before)
    }
}
