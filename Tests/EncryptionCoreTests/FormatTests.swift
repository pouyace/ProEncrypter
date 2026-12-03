import CryptoKit
import XCTest
@testable import EncryptionCore

final class FormatTests: XCTestCase {
    func testHeaderRoundTrip() throws {
        let header = EncryptedFileHeader.makeNew(iterations: 1234, chunkSize: 4096)
        let data = header.serialized()
        XCTAssertEqual(data.count, EncryptedFileHeader.serializedLength)
        XCTAssertEqual(try EncryptedFileHeader(parsing: data), header)
    }

    func testHeaderRejectsWrongMagic() {
        var data = EncryptedFileHeader.makeNew(iterations: 1, chunkSize: 1).serialized()
        data[0] = 0
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: data)) {
            XCTAssertEqual($0 as? EncryptionError, .notAnEncryptedFile)
        }
    }

    func testHeaderRejectsUnknownVersion() {
        var data = EncryptedFileHeader.makeNew(iterations: 1, chunkSize: 1).serialized()
        data[5] = 99
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: data)) {
            XCTAssertEqual($0 as? EncryptionError, .unsupportedVersion(99))
        }
    }

    func testHeaderRejectsAbsurdIterationCount() {
        let header = EncryptedFileHeader(
            keyDerivation: KeyDerivationParameters(iterations: .max, salt: Data(count: 16)),
            noncePrefix: Data(count: 4),
            chunkSize: 64
        )
        XCTAssertThrowsError(try EncryptedFileHeader(parsing: header.serialized())) {
            XCTAssertEqual($0 as? EncryptionError, .corruptedFile)
        }
    }

    func testMetadataFileNameIsSanitised() throws {
        XCTAssertEqual(try FileMetadata(originalFileName: "../../etc/passwd", originalByteCount: 0).sanitizedFileName(), "passwd")
        XCTAssertThrowsError(try FileMetadata(originalFileName: "..", originalByteCount: 0).sanitizedFileName())
        XCTAssertThrowsError(try FileMetadata(originalFileName: "", originalByteCount: 0).sanitizedFileName())
    }

    func testBinaryReaderReadsWhatWriterWrote() throws {
        var writer = BinaryWriter()
        writer.write(UInt8(7))
        writer.write(UInt32(0xDEADBEEF))
        writer.write(UInt64(42))
        var reader = BinaryReader(writer.data)
        XCTAssertEqual(try reader.read(UInt8.self), 7)
        XCTAssertEqual(try reader.read(UInt32.self), 0xDEADBEEF)
        XCTAssertEqual(try reader.read(UInt64.self), 42)
        XCTAssertThrowsError(try reader.read(UInt8.self))
    }

    func testPasswordStrengthOrdering() {
        XCTAssertEqual(PasswordStrength.evaluate(""), .empty)
        XCTAssertEqual(PasswordStrength.evaluate("abc"), .weak)
        XCTAssertEqual(PasswordStrength.evaluate("aaaaaaaaaaaaaaaaaaaa"), .weak)
        XCTAssertGreaterThanOrEqual(PasswordStrength.evaluate("Tr0ub4dor&3x!"), .good)
        XCTAssertEqual(PasswordStrength.evaluate("correct-Horse-battery-staple-42"), .strong)
    }

    func testUniqueFileNamerAvoidsCollisions() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        XCTAssertEqual(UniqueFileNamer.availableURL(in: directory, preferredName: "a.txt").lastPathComponent, "a.txt")
        try Data().write(to: directory.appendingPathComponent("a.txt"))
        XCTAssertEqual(UniqueFileNamer.availableURL(in: directory, preferredName: "a.txt").lastPathComponent, "a 2.txt")
    }
}

final class SecureWipeTests: XCTestCase {
    func testWipeZeroesEveryByte() {
        var secret: [UInt8] = Array("hunter2-hunter2".utf8)
        SecureWipe.wipe(&secret)
        XCTAssertEqual(secret, [UInt8](repeating: 0, count: 15))
    }

    func testWipingAnEmptyBufferIsANoOp() {
        var empty: [UInt8] = []
        SecureWipe.wipe(&empty)
        XCTAssertTrue(empty.isEmpty)
    }

    func testKeyDerivationStillWorksAfterWiping() throws {
        // The derived key must be copied out *before* the local buffer is wiped.
        let parameters = KeyDerivationParameters(iterations: 1_000, salt: Data(repeating: 1, count: KeyDerivationParameters.saltLength))
        let first = try PBKDF2KeyDeriver().deriveKey(from: "pw", parameters: parameters)
        let second = try PBKDF2KeyDeriver().deriveKey(from: "pw", parameters: parameters)
        let firstBytes = first.withUnsafeBytes { Data($0) }
        XCTAssertEqual(firstBytes, second.withUnsafeBytes { Data($0) })
        XCTAssertNotEqual(firstBytes, Data(count: 32), "Not an all-zero key")
    }
}

final class ByteSizeTests: XCTestCase {
    func testEnglishUsesWesternDigits() {
        XCTAssertEqual(ByteSize.format(Int64(1_500_000), locale: Locale(identifier: "en_US")), "1.5 MB")
    }

    func testPersianUsesPersianDigits() {
        let text = ByteSize.format(Int64(1_500_000), locale: Locale(identifier: "fa_IR"))
        let persianDigits = Set("۰۱۲۳۴۵۶۷۸۹")
        XCTAssertTrue(text.contains(where: persianDigits.contains), text)
        XCTAssertFalse(text.contains { $0.isASCII && $0.isNumber }, text)
    }

    func testIntAndInt64AgreeOnTheSameCount() {
        let locale = Locale(identifier: "en_US")
        XCTAssertEqual(ByteSize.format(2048, locale: locale), ByteSize.format(Int64(2048), locale: locale))
    }
}
