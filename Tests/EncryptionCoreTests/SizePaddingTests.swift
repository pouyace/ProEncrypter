import XCTest
@testable import EncryptionCore

final class SizePaddingTests: XCTestCase {
    func testSmallFilesShareTheMinimumSize() {
        for length: UInt64 in [0, 1, 500, 1024] {
            XCTAssertEqual(SizePadding.paddedLength(for: length), 1024)
        }
    }

    func testPaddingRoundsUpWithBoundedOverhead() {
        for length: UInt64 in [1025, 4_000, 65_537, 1_000_000, 123_456_789, 5_000_000_000] {
            let padded = SizePadding.paddedLength(for: length)
            XCTAssertGreaterThanOrEqual(padded, length)
            XCTAssertLessThan(Double(padded - length) / Double(length), 0.12, "length \(length)")
        }
        XCTAssertEqual(SizePadding.paddedLength(for: 1_000_000), 1_015_808)
    }

    func testNearbySizesBecomeIndistinguishable() {
        let sizes = Set((1_000_000..<1_010_000).map { SizePadding.paddedLength(for: UInt64($0)) })
        XCTAssertEqual(sizes.count, 1)
    }

    func testHugeLengthsDoNotOverflow() {
        XCTAssertEqual(SizePadding.paddedLength(for: .max), .max)
    }

    func testTheClearHeaderTellsPaddingOnlyForFormatsOneAndTwo() {
        XCTAssertEqual(EncryptedFileHeader.makeNew(iterations: 1_000, chunkSize: 64).paddingFromHeader, false)
        XCTAssertEqual(EncryptedFileHeader.makeNew(iterations: 1_000, chunkSize: 64, padded: true).paddingFromHeader, true)
        let keyfile = EncryptedFileHeader.makeNew(iterations: 1_000, chunkSize: 64, algorithm: .pbkdf2SHA256Keyfile)
        XCTAssertNil(keyfile.paddingFromHeader, "Format 3 keeps it in the encrypted metadata")
    }
}

final class PaddedFileTests: XCTestCase {
    private var workspace: URL!
    private let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)
    private var encryptor: FileEncryptor { FileEncryptor(configuration: configuration) }
    private let padded = EncryptionOptions(hidesFileSize: true)

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("PaddedFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testPaddedFilesDecryptToTheExactOriginal() throws {
        // Content ending mid-chunk, on a chunk boundary, and padding spanning many chunks.
        for size in [0, 1, 63, 64, 65, 1_000, 3_000] {
            let original = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 7 &+ 3) })
            let encrypted = try encrypt(original, name: "clip-\(size).mov")

            XCTAssertEqual(EncryptedFileInspector.header(at: encrypted)?.version, EncryptedFileHeader.paddedVersion)
            let content = try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "pw")
            XCTAssertEqual(content.data, original, "size \(size)")

            let out = workspace.appendingPathComponent("out-\(size)")
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            let restored = try FileDecryptor().decrypt(fileAt: encrypted, into: out, password: "pw")
            XCTAssertEqual(try Data(contentsOf: restored), original, "size \(size) on disk")
        }
    }

    func testSimilarSizesProduceEqualLengthFiles() throws {
        let a = try encrypt(Data(repeating: 1, count: 1_100), name: "a")
        let b = try encrypt(Data(repeating: 2, count: 1_130), name: "b")
        XCTAssertEqual(try fileSize(a), try fileSize(b))
    }

    func testPaddedFilesHideTheDigitsOfTheSizeAndTheNameLength() throws {
        // Sizes 9 / 10 and names of different lengths used to change the metadata's JSON length.
        let a = try encrypt(Data(repeating: 1, count: 9), name: "a")
        let b = try encrypt(Data(repeating: 2, count: 10), name: "a much longer name.txt")
        XCTAssertEqual(try fileSize(a), try fileSize(b))

        let metadata = FileMetadata(originalFileName: "x", originalByteCount: 9, paddingByteCount: 1_015)
        let encoded = try metadata.encoded()
        XCTAssertEqual(encoded.count % FileMetadata.paddedBlockLength, 0)
        XCTAssertEqual(try FileMetadata.decode(from: encoded).paddingByteCount, 1_015, "Trailing spaces are valid JSON")
    }

    func testUnpaddedFilesStayVersionOne() throws {
        let plain = try encryptor.encrypt(
            fileAt: try write(Data(count: 10), name: "plain.txt"),
            into: workspace,
            password: "pw"
        )
        XCTAssertEqual(EncryptedFileInspector.header(at: plain)?.version, 1)
        XCTAssertNil(try FileMetadata.decode(from: try FileMetadata(originalFileName: "x", originalByteCount: 1).encoded()).paddingByteCount)
        XCTAssertFalse(String(decoding: try FileMetadata(originalFileName: "x", originalByteCount: 1).encoded(), as: UTF8.self).contains("padding"))
    }

    func testChangingThePasswordKeepsTheSizeHidden() throws {
        let original = Data(repeating: 9, count: 700)
        let encrypted = try encrypt(original, name: "notes.txt")

        try PasswordChanger(encryptor: encryptor).changePassword(ofFileAt: encrypted, from: "pw", to: "new")

        XCTAssertEqual(EncryptedFileInspector.header(at: encrypted)?.version, 2)
        XCTAssertEqual(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "new").data, original)
    }

    func testMetadataThatDisagreesWithTheHeaderIsRejected() throws {
        // A v2 header whose metadata lacks padding (or vice versa) cannot come from this app.
        let header = EncryptedFileHeader.makeNew(iterations: 1_000, chunkSize: 64, padded: true)
        let key = try PBKDF2KeyDeriver().deriveKey(from: "pw", parameters: header.keyDerivation)
        let cipher = RecordCipher(key: key, header: header)
        let metadata = FileMetadata(originalFileName: "x", originalByteCount: 0)
        let handle = try makeOutput("forged.pxenc")
        try handle.write(contentsOf: header.serialized())
        try RecordIO.write(try cipher.seal(try metadata.encoded(), kind: .metadata, index: 0), kind: .metadata, to: handle)
        try RecordIO.write(try cipher.seal(Data(), kind: .finalData, index: 1), kind: .finalData, to: handle)
        try handle.close()

        XCTAssertThrowsError(try FileDecryptor().verify(fileAt: workspace.appendingPathComponent("forged.pxenc"), password: "pw")) {
            XCTAssertEqual($0 as? EncryptionError, .corruptedFile)
        }
    }

    // MARK: - Helpers

    private func encrypt(_ data: Data, name: String) throws -> URL {
        try encryptor.encrypt(fileAt: try write(data, name: name), into: workspace, password: "pw", options: padded)
    }

    private func write(_ data: Data, name: String) throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func makeOutput(_ name: String) throws -> FileHandle {
        let url = workspace.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return try FileHandle(forWritingTo: url)
    }

    private func fileSize(_ url: URL) throws -> Int {
        try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
    }
}
