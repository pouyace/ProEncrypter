import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class UpgradeWeakerFilesTests: XCTestCase {
    private var processor: FakeFileProcessor!
    private var changer: FakePasswordChanger!
    private var preferences: PreferencesModel!
    private var viewModel: EncryptionViewModel!
    private var notifier: RecordingNotifier!

    private let old = URL(fileURLWithPath: "/tmp/old.pxenc")
    private let older = URL(fileURLWithPath: "/tmp/older.pxenc")
    private let current = URL(fileURLWithPath: "/tmp/current.pxenc")
    private let photo = URL(fileURLWithPath: "/tmp/photo.jpg")

    override func setUp() async throws {
        processor = FakeFileProcessor(encryptedFiles: [old, older, current])
        processor.securityLevels = [old: .standard, older: .standard, current: .high]
        changer = FakePasswordChanger()
        changer.onChange = { [processor] url, level in processor?.securityLevels[url] = level }
        preferences = PreferencesModel(store: PreferencesStore(defaults: .ephemeral()))
        preferences.preferences.securityLevel = .high
        notifier = RecordingNotifier()
        viewModel = EncryptionViewModel(
            processor: processor,
            preferencesModel: preferences,
            notifier: notifier,
            passwordChanger: changer
        )
        viewModel.add([old, older, current, photo])
    }

    func testOnlyWeakerEncryptedFilesAreOffered() {
        XCTAssertEqual(viewModel.weakerItems.map(\.url), [old, older])
        XCTAssertEqual(viewModel.upgradeTitle, "Upgrade 2 Weaker Files")
        XCTAssertFalse(viewModel.canUpgradeWeakerFiles, "Needs a password")
        viewModel.password = "pw"
        XCTAssertTrue(viewModel.canUpgradeWeakerFiles)
    }

    func testUpgradeKeepsPasswordsAndReturnsRowsToPending() async {
        viewModel.password = "pw"

        await viewModel.upgradeWeakerFiles()?.value

        XCTAssertEqual(changer.requests.map(\.url), [old, older])
        XCTAssertTrue(changer.requests.allSatisfy { $0.new == nil && $0.old == "pw" && $0.level == .high })
        XCTAssertEqual(viewModel.items.map(\.status), [.pending, .pending, .pending, .pending])
        XCTAssertEqual(viewModel.items[0].securityLevel, .high, "Inspection refreshed")
        XCTAssertTrue(viewModel.weakerItems.isEmpty)
        XCTAssertFalse(viewModel.isProcessing)
    }

    func testUpgradeUsesTheChosenKeyfile() async throws {
        let workspace = FileManager.default.temporaryDirectory.appendingPathComponent("Upgrade-\(UUID().uuidString).key")
        defer { try? FileManager.default.removeItem(at: workspace) }
        viewModel.createKeyfile(at: workspace)
        let keyfile = try XCTUnwrap(viewModel.keyfile?.keyfile)
        viewModel.password = "pw"

        await viewModel.upgradeWeakerFiles()?.value

        XCTAssertEqual(changer.requests.map(\.keyfile), [keyfile, keyfile])
    }

    func testOneFailureDoesNotStopTheOthers() async {
        viewModel.password = "pw"
        changer.failures = [old: EncryptionError.wrongPassword]

        await viewModel.upgradeWeakerFiles()?.value

        XCTAssertEqual(viewModel.items[0].status, .failed(message: EncryptionError.wrongPassword.localizedDescription))
        XCTAssertEqual(viewModel.items[1].status, .pending)
        XCTAssertEqual(viewModel.items[1].securityLevel, .high)
        XCTAssertEqual(notifier.summaries.map(\.upgraded), [1])
        XCTAssertEqual(notifier.summaries.map(\.failed), [1])
    }

    func testFinishedUpgradeRunIsAnnounced() async throws {
        viewModel.password = "pw"

        await viewModel.upgradeWeakerFiles()?.value

        let summary = try XCTUnwrap(notifier.summaries.last)
        XCTAssertEqual(notifier.summaries.count, 1)
        XCTAssertEqual(summary.upgraded, 2)
        XCTAssertEqual(summary.title, "All done")
        XCTAssertEqual(summary.body, "2 files upgraded.")
    }

    func testSavedPasswordsAllowUpgradingWithoutTyping() {
        processor.rememberedFiles = [old, older]
        viewModel.refreshInspection(for: old)
        viewModel.refreshInspection(for: older)
        XCTAssertTrue(viewModel.canUpgradeWeakerFiles)
    }
}
