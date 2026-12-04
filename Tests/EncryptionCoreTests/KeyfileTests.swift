import CryptoKit
import XCTest
@testable import EncryptionCore

final class KeyfileTests: XCTestCase {
    private var workspace: URL!
    private let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)
    private var keyfile: Keyfile!
    private var withKeyfile: KeyfileKeyDeriver { KeyfileKeyDeriver(keyfile: keyfile) }

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyfileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        keyfile = try Keyfile(contentsOf: try write(Keyfile.generateContents(), name: "my.key"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    // MARK: - Keyfile

    func testDigestIsTheSHA256OfTheContents() throws {
        let contents = Data(repeating: 42, count: 3 << 20)   // several read chunks
        let keyfile = try Keyfile(contentsOf: try write(contents, name: "photo.jpg"))
        XCTAssertEqual(keyfile.digest, Data(SHA256.hash(data: contents)))
    }

    func testEmptyOrMissingKeyfilesAreRefused() throws {
        for url in [try write(Data(), name: "empty"), workspace.appendingPathComponent("missing")] {
            XCTAssertThrowsError(try Keyfile(contentsOf: url)) {
                XCTAssertEqual($0 as? EncryptionError, .invalidKeyfile)
            }
        }
    }

    func testGeneratedKeyfilesAreRandom() {
        XCTAssertEqual(Keyfile.generateContents().count, 64)
        XCTAssertNotEqual(Keyfile.generateContents(), Keyfile.generateContents())
    }

    // MARK: - Encrypting with a keyfile

    func testFileNeedsBothThePasswordAndTheKeyfile() throws {
        let original = Data((0..<500).map { UInt8($0 % 251) })
        let encrypted = try encrypt(original, deriver: withKeyfile)

        let header = try XCTUnwrap(EncryptedFileInspector.header(at: encrypted))
        XCTAssertEqual(header.version, EncryptedFileHeader.keyfileVersion)
        XCTAssertTrue(EncryptedFileInspector.requiresKeyfile(at: encrypted))

        XCTAssertEqual(try FileDecryptor(keyDeriver: withKeyfile).decryptInMemory(fileAt: encrypted, password: "pw").data, original)

        XCTAssertThrowsError(try FileDecryptor().verify(fileAt: encrypted, password: "pw")) {
            XCTAssertEqual($0 as? EncryptionError, .keyfileRequired, "Password alone")
        }
        let otherKeyfile = KeyfileKeyDeriver(keyfile: Keyfile(digest: Data(repeating: 1, count: 32)))
        XCTAssertThrowsError(try FileDecryptor(keyDeriver: otherKeyfile).verify(fileAt: encrypted, password: "pw")) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword, "Wrong keyfile")
        }
        XCTAssertThrowsError(try FileDecryptor(keyDeriver: withKeyfile).verify(fileAt: encrypted, password: "nope")) {
            XCTAssertEqual($0 as? EncryptionError, .wrongPassword, "Right keyfile, wrong password")
        }
    }

    func testKeyfileFilesCanAlsoHideTheirSize() throws {
        let original = Data(repeating: 9, count: 300)
        let padded = try encrypt(original, deriver: withKeyfile, options: EncryptionOptions(hidesFileSize: true))
        let plain = try encrypt(original, deriver: withKeyfile, name: "plain.bin")

        XCTAssertGreaterThan(try size(of: padded), try size(of: plain))
        for url in [padded, plain] {
            XCTAssertEqual(try FileDecryptor(keyDeriver: withKeyfile).decryptInMemory(fileAt: url, password: "pw").data, original)
        }
    }

    func testAKeyfileDoesNotLockOutFilesMadeWithoutOne() throws {
        let original = Data("old file".utf8)
        let encrypted = try encrypt(original, deriver: PBKDF2KeyDeriver())
        XCTAssertFalse(EncryptedFileInspector.requiresKeyfile(at: encrypted))
        XCTAssertEqual(try FileDecryptor(keyDeriver: withKeyfile).decryptInMemory(fileAt: encrypted, password: "pw").data, original)
    }

    func testChangingThePasswordKeepsTheKeyfileRequirement() throws {
        let original = Data("plans".utf8)
        let encrypted = try encrypt(original, deriver: withKeyfile)
        let changer = PasswordChanger(
            encryptor: FileEncryptor(configuration: configuration, keyDeriver: withKeyfile),
            decryptor: FileDecryptor(keyDeriver: withKeyfile)
        )

        try changer.changePassword(ofFileAt: encrypted, from: "pw", to: "new")

        XCTAssertTrue(EncryptedFileInspector.requiresKeyfile(at: encrypted))
        XCTAssertEqual(try FileDecryptor(keyDeriver: withKeyfile).decryptInMemory(fileAt: encrypted, password: "new").data, original)
    }

    func testAddingAndRemovingAKeyfile() throws {
        let original = Data("plans".utf8)
        let encrypted = try encrypt(original, deriver: PBKDF2KeyDeriver(), options: EncryptionOptions(hidesFileSize: true))

        try reencrypt(encrypted, change: .add)
        XCTAssertTrue(EncryptedFileInspector.requiresKeyfile(at: encrypted))
        XCTAssertThrowsError(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "pw"))
        XCTAssertEqual(try FileDecryptor(keyDeriver: withKeyfile).decryptInMemory(fileAt: encrypted, password: "pw").data, original)
        XCTAssertEqual(EncryptedFileInspector.header(at: encrypted)?.version, EncryptedFileHeader.keyfileVersion)

        try reencrypt(encrypted, change: .remove)
        XCTAssertFalse(EncryptedFileInspector.requiresKeyfile(at: encrypted))
        XCTAssertEqual(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "pw").data, original)
        XCTAssertEqual(EncryptedFileInspector.header(at: encrypted)?.version, EncryptedFileHeader.paddedVersion, "Padding survives both")
    }

    func testDeriversFollowTheRequestedChange() throws {
        let plain = try encrypt(Data("a".utf8), deriver: PBKDF2KeyDeriver(), name: "plain.bin")
        let locked = try encrypt(Data("b".utf8), deriver: withKeyfile, name: "locked.bin")

        let kept = try PasswordChanger.keyDerivers(for: plain, keyfile: keyfile)
        XCTAssertEqual(kept.locking.algorithm, .pbkdf2SHA256, "Never added without being asked")
        XCTAssertEqual(try PasswordChanger.keyDerivers(for: locked, keyfile: keyfile).locking.algorithm, .pbkdf2SHA256Keyfile)
        XCTAssertEqual(try PasswordChanger.keyDerivers(for: plain, keyfile: nil, change: .remove).opening.algorithm, .pbkdf2SHA256)

        for (url, change) in [(locked, KeyfileChange.keep), (locked, .remove), (plain, .add)] {
            XCTAssertThrowsError(try PasswordChanger.keyDerivers(for: url, keyfile: nil, change: change), "\(change)") {
                XCTAssertEqual($0 as? EncryptionError, .keyfileRequired)
            }
        }
    }

    // MARK: - Header consistency

    func testVersionAndAlgorithmMustAgree() {
        let mismatched = [
            (EncryptedFileHeader.keyfileVersion, KDFAlgorithm.pbkdf2SHA256),
            (EncryptedFileHeader.currentVersion, KDFAlgorithm.pbkdf2SHA256Keyfile),
            (EncryptedFileHeader.paddedVersion, KDFAlgorithm.pbkdf2SHA256Keyfile)
        ]
        for (version, algorithm) in mismatched {
            let header = EncryptedFileHeader(
                version: version,
                keyDerivation: KeyDerivationParameters(algorithm: algorithm, iterations: 1_000, salt: Data(count: 16)),
                noncePrefix: Data(count: 4),
                chunkSize: 64
            )
            XCTAssertThrowsError(try EncryptedFileHeader(parsing: header.serialized()), "v\(version) + \(algorithm)") {
                XCTAssertEqual($0 as? EncryptionError, .corruptedFile)
            }
        }
    }

    // MARK: - Helpers

    private func reencrypt(_ url: URL, change: KeyfileChange) throws {
        let derivers = try PasswordChanger.keyDerivers(for: url, keyfile: keyfile, change: change)
        try PasswordChanger(
            encryptor: FileEncryptor(configuration: configuration, keyDeriver: derivers.locking),
            decryptor: FileDecryptor(keyDeriver: derivers.opening)
        ).changePassword(ofFileAt: url, from: "pw", to: "pw")
    }

    private func encrypt(
        _ data: Data,
        deriver: KeyDeriving,
        options: EncryptionOptions = EncryptionOptions(),
        name: String = "secret.bin"
    ) throws -> URL {
        try FileEncryptor(configuration: configuration, keyDeriver: deriver)
            .encrypt(fileAt: try write(data, name: name), into: workspace, password: "pw", options: options)
    }

    private func write(_ data: Data, name: String) throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func size(of url: URL) throws -> Int {
        try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
    }
}
