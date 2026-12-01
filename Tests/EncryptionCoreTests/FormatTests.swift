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
