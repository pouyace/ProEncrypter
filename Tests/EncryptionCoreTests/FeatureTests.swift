import XCTest
@testable import EncryptionCore

final class FeatureTests: XCTestCase {
    private var workspace: URL!
    private let password = "s3cret-Password!"

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProEncrypterFeatureTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    // MARK: - Hidden file names

    func testHiddenFileNameUsesRandomNameButRestoresOriginal() throws {
        let source = workspace.appendingPathComponent("salary 2026.xlsx")
        try Data("numbers".utf8).write(to: source)
        let encryptor = FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000))

        let encrypted = try encryptor.encrypt(
            fileAt: source, into: workspace, password: password,
            options: EncryptionOptions(hidesFileName: true)
        )
        XCTAssertFalse(encrypted.lastPathComponent.contains("salary"))
        XCTAssertEqual(encrypted.pathExtension, "pxenc")

        let outputDirectory = workspace.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let restored = try FileDecryptor().decrypt(fileAt: encrypted, into: outputDirectory, password: password)
        XCTAssertEqual(restored.lastPathComponent, "salary 2026.xlsx")
    }

    // MARK: - Folder collection

    func testCollectorExpandsFoldersRecursivelyAndSkipsHiddenFiles() throws {
        let folder = workspace.appendingPathComponent("Album")
        let nested = folder.appendingPathComponent("Trip")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let a = folder.appendingPathComponent("a.jpg")
        let b = nested.appendingPathComponent("b.mov")
        for url in [a, b, folder.appendingPathComponent(".DS_Store")] {
            try Data([1]).write(to: url)
        }
        let loose = workspace.appendingPathComponent("note.txt")
        try Data([2]).write(to: loose)

        let files = FileCollector.collectFiles(from: [loose, folder, loose])
        XCTAssertEqual(files.map(\.lastPathComponent), ["note.txt", "a.jpg", "b.mov"])
    }

    func testCollectorIgnoresMissingItems() {
        let missing = workspace.appendingPathComponent("does-not-exist")
        XCTAssertEqual(FileCollector.collectFiles(from: [missing]), [])
    }
}
