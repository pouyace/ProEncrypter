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

/// Small encrypted files travel as text blocks and come back as the same `.pxenc` file.
final class FileTextBlockTests: XCTestCase {
    private let encryptor = FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000))
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("FileTextBlockTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func encryptedPhoto() throws -> URL {
        let photo = folder.appendingPathComponent("beach.jpg")
        try Data((0..<3_000).map { UInt8($0 % 251) }).write(to: photo)
        return try encryptor.encrypt(fileAt: photo, into: folder, password: "pw")
    }

    func testAFileBecomesABlockAndTheSameFileAgain() throws {
        let encrypted = try encryptedPhoto()
        let block = try TextArmor.block(forEncryptedFileAt: encrypted)
        XCTAssertTrue(TextArmor.containsBlock(block))
        XCTAssertFalse(block.contains("beach"), "The name stays encrypted")

        let received = folder.appendingPathComponent("received", isDirectory: true)
        try FileManager.default.createDirectory(at: received, withIntermediateDirectories: true)
        let saved = try TextArmor.saveBlock("Here you go:\n" + block + "\nbye", into: received)
        XCTAssertEqual(saved.lastPathComponent, "Text Block.pxenc")
        XCTAssertEqual(try Data(contentsOf: saved), try Data(contentsOf: encrypted), "Byte for byte the same file")
        XCTAssertEqual(try TextArmor.saveBlock(block, into: received).lastPathComponent, "Text Block 2.pxenc", "Never overwrites")

        let restored = try FileDecryptor().decryptInMemory(fileAt: saved, password: "pw")
        XCTAssertEqual(restored.fileName, "beach.jpg")
    }

    func testOnlySmallEncryptedFilesBecomeBlocks() throws {
        let plain = folder.appendingPathComponent("note.txt")
        try Data("not encrypted".utf8).write(to: plain)
        XCTAssertThrowsError(try TextArmor.block(forEncryptedFileAt: plain)) {
            XCTAssertEqual($0 as? EncryptionError, .notAnEncryptedFile)
        }

        let large = folder.appendingPathComponent("large.pxenc")
        XCTAssertTrue(FileManager.default.createFile(atPath: large.path, contents: nil))
        let handle = try FileHandle(forWritingTo: large)
        try handle.truncate(atOffset: TextArmor.maximumFileByteCount + 1)
        try handle.close()
        XCTAssertFalse(TextArmor.fitsInBlock(fileAt: large))
        XCTAssertThrowsError(try TextArmor.block(forEncryptedFileAt: large)) {
            XCTAssertEqual($0 as? EncryptionError, .tooLargeForTextBlock(limit: TextArmor.maximumFileByteCount))
        }
        XCTAssertFalse(TextArmor.fitsInBlock(fileAt: folder.appendingPathComponent("missing.pxenc")))
    }

    func testABlockThatIsNotAnEncryptedFileIsNotSaved() throws {
        XCTAssertThrowsError(try TextArmor.saveBlock(TextArmor.wrap(Data("hello".utf8)), into: folder)) {
            XCTAssertEqual($0 as? EncryptionError, .notAnEncryptedFile)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [], "Nothing left behind")
    }

    func testTheTextWindowPointsAFileBlockToSaveAsFile() throws {
        let block = try TextArmor.block(forEncryptedFileAt: try encryptedPhoto())
        XCTAssertThrowsError(try TextEncryptor().decrypt(block, password: "pw")) {
            XCTAssertEqual($0 as? EncryptionError, .textBlockHoldsFile(name: "beach.jpg"))
        }
    }
}
