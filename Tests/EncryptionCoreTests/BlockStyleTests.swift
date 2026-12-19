import XCTest
@testable import EncryptionCore

/// Disguised text blocks: every style carries the same container and is recognised on paste,
/// while ordinary text in the same alphabet is never taken for a block.
final class BlockStyleTests: XCTestCase {
    private let texts = TextEncryptor(
        encryptor: FileEncryptor(configuration: CryptoConfiguration(chunkSize: 4096, iterations: 1_000))
    )

    func testEveryStyleRoundTripsAndIsRecognised() throws {
        for style in BlockStyle.allCases {
            for message in ["yes", "سلام — meet at nine 🌍", String(repeating: "a longer message ", count: 40)] {
                let written = try texts.encrypt(message, password: "pw", style: style)
                XCTAssertEqual(BlockStyle.style(of: written), style, "\(style)")
                XCTAssertEqual(try texts.decrypt(written, password: "pw"), message, "\(style)")
            }
        }
    }

    func testTheSameContainerInEveryStyle() throws {
        let container = try TextArmor.unwrap(try texts.encrypt("hi", password: "pw"))
        for style in BlockStyle.allCases {
            XCTAssertEqual(BlockStyle.container(in: style.encode(container)), container, "\(style)")
        }
    }

    func testDisguisesLookTheirPart() throws {
        let container = try TextArmor.unwrap(try texts.encrypt("hi", password: "pw"))

        let words = BlockStyle.words.encode(container)
        XCTAssertTrue(words.first?.isUppercase == true && words.hasSuffix("."))
        XCTAssertTrue(words.lowercased().split { !$0.isLetter }.allSatisfy { BlockStyle.wordList.contains(String($0)) })

        let emoji = BlockStyle.emoji.encode(container)
        XCTAssertTrue(emoji.unicodeScalars.allSatisfy { $0 == "\n" || $0.properties.isEmoji })
        let everyByte = BlockStyle.emoji.encode(Data(0...255))
        XCTAssertTrue(everyByte.unicodeScalars.allSatisfy { $0 == "\n" || $0.properties.isEmoji }, "All 256 symbols are emoji")

        let persian = BlockStyle.persian.encode(container)
        let alphabet = Set(BlockStyle.persianAlphabet)
        XCTAssertTrue(persian.unicodeScalars.allSatisfy { $0 == " " || $0 == "\n" || alphabet.contains($0) })

        for disguised in [words, emoji, persian] {
            XCTAssertFalse(disguised.contains("PXENC"))
            XCTAssertFalse(disguised.contains(TextArmor.beginMarker))
        }
        XCTAssertEqual(BlockStyle.wordList.count, 256)
        XCTAssertEqual(Set(BlockStyle.wordList).count, 256)
        XCTAssertEqual(alphabet.count, 32)
    }

    func testDisguisedBlocksDoNotStartAlike() throws {
        let first = try texts.encrypt("hi", password: "pw", style: .words)
        let second = try texts.encrypt("hi", password: "pw", style: .words)
        XCTAssertNotEqual(first, second, "Fresh salt each time")
    }

    func testMessengerChangesAreTolerated() throws {
        let words = try texts.encrypt("hi", password: "pw", style: .words)
        XCTAssertEqual(try texts.decrypt(words.uppercased().replacingOccurrences(of: ".", with: ",\n"), password: "pw"), "hi")

        let emoji = try texts.encrypt("hi", password: "pw", style: .emoji)
        let withSelectors = String(String.UnicodeScalarView(emoji.unicodeScalars.flatMap { [$0, "\u{FE0F}"] }))
        XCTAssertEqual(try texts.decrypt("  " + withSelectors + "\n", password: "pw"), "hi")

        let persian = try texts.encrypt("hi", password: "pw", style: .persian)
        let arabicForms = persian.replacingOccurrences(of: "ی", with: "\u{064A}").replacingOccurrences(of: "ک", with: "\u{0643}")
        XCTAssertEqual(try texts.decrypt(arabicForms.replacingOccurrences(of: " ", with: "\u{200C}"), password: "pw"), "hi")
    }

    func testOrdinaryTextIsNotABlock() {
        for text in [
            "",
            "Meet me by the river at noon.",
            "Apple tree river moon star rain snow.",
            "🐶🐱🐭🐹 🐰",
            "سلام دوست من، فردا ساعت نه همدیگر را ببینیم",
            "سلام دوست من فردا ساعت نه همدیگر را ببینیم و با هم به پارک برویم چون هوا خوب است",
            String(repeating: "ب", count: 600),
            String(repeating: "\u{1F400}", count: 600)
        ] {
            XCTAssertNil(BlockStyle.style(of: text), text)
        }
    }

    func testDamagedDisguisesAreRejectedOrDetected() throws {
        let emoji = try texts.encrypt("hi", password: "pw", style: .emoji)
        XCTAssertNil(BlockStyle.style(of: "From Sara: " + emoji), "A disguise must be pasted on its own")

        var scalars = Array(emoji.unicodeScalars)
        let last = scalars.count - 1   // in the final authentication tag
        scalars[last] = scalars[last] == "\u{1F400}" ? "\u{1F401}" : "\u{1F400}"
        let tampered = String(String.UnicodeScalarView(scalars))
        XCTAssertThrowsError(try texts.decrypt(tampered, password: "pw")) {
            XCTAssertEqual($0 as? EncryptionError, .corruptedFile)
        }
    }

    func testShortMessagesShareOneLengthPerStyle() throws {
        for style in BlockStyle.allCases {
            let short = try texts.encrypt("no", password: "pw", style: style)
            let longer = try texts.encrypt("TOP SECRET: meet at nine by the bridge", password: "pw", style: style)
            XCTAssertEqual(
                BlockStyle.container(in: short)?.count, BlockStyle.container(in: longer)?.count,
                "\(style): padded to \(TextEncryptor.minimumPaddedLength) bytes"
            )
        }
    }

    func testAFileCopiedInADisguiseCanBeSavedAgain() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BlockStyleTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try TextArmor.unwrap(try texts.encrypt("hi", password: "pw"))
        let saved = try TextArmor.saveBlock(BlockStyle.persian.encode(container), into: folder)
        XCTAssertEqual(try Data(contentsOf: saved), container)
    }
}
