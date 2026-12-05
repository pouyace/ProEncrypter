import Combine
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

    func testRowsNameTheKeyfileThatOpenedThemUntilAutoClear() async throws {
        let url = workspace.appendingPathComponent("travel.key")
        viewModel.createKeyfile(at: url)
        viewModel.add([locked])
        viewModel.password = "pw"
        XCTAssertNil(viewModel.items[0].openingKeyfileName)

        await viewModel.verify(viewModel.items[0])?.value

        XCTAssertEqual(viewModel.items[0].openingKeyfileName, "travel.key")
        XCTAssertTrue(viewModel.items[0].accessibilitySummary.contains("opens with travel.key"))
        viewModel.clearKeyfile()
        XCTAssertEqual(viewModel.items[0].openingKeyfileName, "travel.key", "Switching keyfiles keeps the hint")
        viewModel.clearPassword()
        XCTAssertNil(viewModel.items[0].openingKeyfileName, "Auto-clear forgets it")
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

/// "Remember where the keyfile is": a bookmark only, opt-in, forgotten when switched off.
@MainActor
final class LastKeyfileTests: XCTestCase {
    private var workspace: URL!
    private var defaults: UserDefaults!
    private var preferences: PreferencesModel!
    private var viewModel: EncryptionViewModel!

    override func setUp() async throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("LastKeyfileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        defaults = .ephemeral()
        preferences = PreferencesModel(store: PreferencesStore(defaults: defaults))
        viewModel = EncryptionViewModel(processor: FakeFileProcessor(), preferencesModel: preferences, notifier: RecordingNotifier())
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    private func makeKeyfile(_ name: String = "my.key") throws -> URL {
        let url = workspace.appendingPathComponent(name)
        try Keyfile.generateContents().write(to: url)
        return url
    }

    func testOffByDefaultSoNothingIsRemembered() throws {
        viewModel.useKeyfile(at: try makeKeyfile())
        viewModel.clearKeyfile()
        XCTAssertFalse(preferences.preferences.remembersKeyfileLocation)
        XCTAssertNil(viewModel.lastKeyfileName)
        XCTAssertNil(PreferencesStore(defaults: defaults).keyfileLocationName())
    }

    func testRememberedKeyfileIsOfferedAgainAfterClearingAndRelaunch() throws {
        preferences.preferences.remembersKeyfileLocation = true
        let url = try makeKeyfile()
        viewModel.useKeyfile(at: url)
        let digest = try XCTUnwrap(viewModel.keyfile?.keyfile)
        XCTAssertNil(viewModel.lastKeyfileName, "Not offered while one is chosen")

        viewModel.clearPassword()
        XCTAssertNil(viewModel.keyfile, "Auto-clear still forgets the keyfile itself")
        XCTAssertEqual(viewModel.lastKeyfileName, "my.key")

        let relaunched = EncryptionViewModel(
            processor: FakeFileProcessor(),
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: defaults)),
            notifier: RecordingNotifier()
        )
        XCTAssertEqual(relaunched.lastKeyfileName, "my.key")
        relaunched.useLastKeyfile()
        XCTAssertEqual(relaunched.keyfile?.keyfile, digest, "Read again from the file; the digest is never stored")
    }

    func testRenamedKeyfileIsStillFound() throws {
        preferences.preferences.remembersKeyfileLocation = true
        let url = try makeKeyfile()
        viewModel.useKeyfile(at: url)
        viewModel.clearKeyfile()
        let renamed = workspace.appendingPathComponent("renamed.key")
        try FileManager.default.moveItem(at: url, to: renamed)

        viewModel.useLastKeyfile()

        XCTAssertEqual(viewModel.keyfile?.name, "renamed.key")
        XCTAssertNil(viewModel.keyfileError)
    }

    func testDeletedKeyfileShowsAnError() throws {
        preferences.preferences.remembersKeyfileLocation = true
        let url = try makeKeyfile()
        viewModel.useKeyfile(at: url)
        viewModel.clearKeyfile()
        try FileManager.default.removeItem(at: url)

        viewModel.useLastKeyfile()

        XCTAssertNil(viewModel.keyfile)
        XCTAssertNotNil(viewModel.keyfileError)
    }

    func testSwitchingOffForgetsTheLocation() throws {
        preferences.preferences.remembersKeyfileLocation = true
        viewModel.useKeyfile(at: try makeKeyfile())
        viewModel.clearKeyfile()

        preferences.preferences.remembersKeyfileLocation = false
        XCTAssertNil(viewModel.lastKeyfileName)
        preferences.preferences.remembersKeyfileLocation = true
        XCTAssertNil(viewModel.lastKeyfileName, "Switching back on does not bring it back")
        XCTAssertNil(PreferencesStore(defaults: defaults).resolveKeyfileLocation())
    }

    func testSettingChangesRedrawTheMainWindow() {
        var changes = 0
        let observation = viewModel.objectWillChange.sink { _ in changes += 1 }
        preferences.preferences.combinesIntoArchive.toggle()
        XCTAssertGreaterThan(changes, 0)
        observation.cancel()
    }
}
