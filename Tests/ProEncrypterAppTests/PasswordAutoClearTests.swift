import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class PasswordAutoClearTests: XCTestCase {
    private var clock = Date(timeIntervalSince1970: 1_000_000)
    private var preferences: PreferencesModel!
    private var viewModel: EncryptionViewModel!

    override func setUp() async throws {
        preferences = PreferencesModel(store: PreferencesStore(defaults: .ephemeral()))
        viewModel = EncryptionViewModel(
            processor: FakeFileProcessor(),
            preferencesModel: preferences,
            notifier: RecordingNotifier(),
            now: { [unowned self] in self.clock }
        )
    }

    func testPasswordIsClearedOnlyAfterTheIdleTimeout() {
        preferences.preferences.passwordAutoClear = .oneMinute
        viewModel.password = "secret"
        viewModel.confirmation = "secret"

        clock += 59
        viewModel.clearPasswordIfIdle()
        XCTAssertEqual(viewModel.password, "secret", "Not idle long enough yet")

        clock += 1
        viewModel.clearPasswordIfIdle()
        XCTAssertEqual(viewModel.password, "")
        XCTAssertEqual(viewModel.confirmation, "")
    }

    func testTypingRestartsTheIdleTimer() {
        preferences.preferences.passwordAutoClear = .oneMinute
        viewModel.password = "secre"
        clock += 50
        viewModel.password = "secret"
        clock += 50

        viewModel.clearPasswordIfIdle()
        XCTAssertEqual(viewModel.password, "secret", "Only 50 s since the last keystroke")
    }

    func testStartingARunCountsAsUse() async {
        preferences.preferences.passwordAutoClear = .oneMinute
        viewModel.add([URL(fileURLWithPath: "/tmp/photo.jpg")])
        viewModel.generatePassword()
        clock += 55
        await viewModel.start()?.value
        clock += 55

        viewModel.clearPasswordIfIdle()
        XCTAssertFalse(viewModel.password.isEmpty)
    }

    func testNeverKeepsThePassword() {
        preferences.preferences.passwordAutoClear = .never
        viewModel.password = "secret"
        clock += 24 * 3600

        viewModel.clearPasswordIfIdle()
        XCTAssertFalse(viewModel.systemDidLock())
        XCTAssertEqual(viewModel.password, "secret")
    }

    func testLockingTheScreenClearsImmediately() {
        viewModel.password = "secret"
        XCTAssertTrue(viewModel.systemDidLock())
        XCTAssertEqual(viewModel.password, "")
    }
}
