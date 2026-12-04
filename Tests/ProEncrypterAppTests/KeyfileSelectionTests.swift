import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class KeyfileSelectionTests: XCTestCase {
    private var workspace: URL!
    private var processor: FakeFileProcessor!
    private var viewModel: EncryptionViewModel!
    private let locked = URL(fileURLWithPath: "/tmp/secret.pxenc")

    override func setUp() async throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyfileSelectionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        processor = FakeFileProcessor(encryptedFiles: [locked])
        processor.keyfileFiles = [locked]
        viewModel = EncryptionViewModel(
            processor: processor,
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())),
            notifier: RecordingNotifier()
        )
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testChoosingAFileUsesItsDigest() throws {
        let url = workspace.appendingPathComponent("holiday.jpg")
        try Data("pixels".utf8).write(to: url)

        viewModel.useKeyfile(at: url)

        XCTAssertEqual(viewModel.keyfile?.name, "holiday.jpg")
        XCTAssertEqual(viewModel.keyfile?.keyfile, try Keyfile(contentsOf: url))
        XCTAssertNil(viewModel.keyfileError)
    }

    func testAnEmptyFileIsRefusedWithAReason() throws {
        let url = workspace.appendingPathComponent("empty")
        try Data().write(to: url)

        viewModel.useKeyfile(at: url)

        XCTAssertNil(viewModel.keyfile)
        XCTAssertEqual(viewModel.keyfileError, EncryptionError.invalidKeyfile.localizedDescription)
    }

    func testCreatedKeyfilesAreRandomPrivateAndSelected() throws {
        let url = workspace.appendingPathComponent("new.key")

        viewModel.createKeyfile(at: url)

        XCTAssertEqual(try Data(contentsOf: url).count, Keyfile.generatedByteCount)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
        XCTAssertEqual(viewModel.keyfile?.url, url)

        viewModel.createKeyfile(at: url)
        XCTAssertNotNil(viewModel.keyfileError, "An existing file is never overwritten")
    }

    func testKeyfileReachesRunsAndVerificationAndIsClearedWithThePassword() async throws {
        let url = workspace.appendingPathComponent("my.key")
        viewModel.createKeyfile(at: url)
        let keyfile = try XCTUnwrap(viewModel.keyfile?.keyfile)
        viewModel.add([locked])
        viewModel.password = "pw"

        await viewModel.verify(viewModel.items[0])?.value
        await viewModel.start()?.value

        XCTAssertEqual(processor.verifiedKeyfiles, [keyfile])
        XCTAssertEqual(processor.receivedSettings.map(\.keyfile), [keyfile])

        viewModel.clearPassword()
        XCTAssertNil(viewModel.keyfile, "Locking or idling forgets the keyfile too")
    }

    func testFilesNeedingAKeyfileAreFlagged() throws {
        viewModel.add([locked])
        XCTAssertTrue(viewModel.items[0].requiresKeyfile)
        XCTAssertEqual(viewModel.itemsNeedingKeyfile.map(\.url), [locked])
        XCTAssertTrue(viewModel.items[0].accessibilitySummary.contains("needs a keyfile"))

        let url = workspace.appendingPathComponent("k.key")
        viewModel.createKeyfile(at: url)
        XCTAssertTrue(viewModel.itemsNeedingKeyfile.isEmpty)
    }
}
