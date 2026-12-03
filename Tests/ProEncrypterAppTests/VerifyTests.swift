import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class VerifyTests: XCTestCase {
    private var processor: FakeFileProcessor!
    private var viewModel: EncryptionViewModel!

    private let locked = URL(fileURLWithPath: "/tmp/secret.pxenc")
    private let photo = URL(fileURLWithPath: "/tmp/photo.jpg")

    override func setUp() async throws {
        processor = FakeFileProcessor(encryptedFiles: [locked])
        viewModel = EncryptionViewModel(
            processor: processor,
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())),
            notifier: RecordingNotifier()
        )
        viewModel.add([photo, locked])
    }

    func testOnlyReadyEncryptedFilesWithAPasswordCanBeVerified() {
        XCTAssertFalse(viewModel.canVerify(viewModel.items[1]), "No password yet")
        viewModel.password = "pw"
        XCTAssertTrue(viewModel.canVerify(viewModel.items[1]))
        XCTAssertFalse(viewModel.canVerify(viewModel.items[0]), "Plain files have nothing to verify")
    }

    func testSavedPasswordIsEnough() {
        processor.rememberedFiles = [locked]
        viewModel.refreshInspection(for: locked)
        XCTAssertTrue(viewModel.canVerify(viewModel.items[1]))
    }

    func testSuccessReportsContentsAndLeavesTheRowReady() async throws {
        viewModel.password = "pw"

        await viewModel.verify(viewModel.items[1])?.value

        XCTAssertEqual(processor.verifiedFiles.map(\.url), [locked])
        XCTAssertEqual(processor.verifiedFiles.first?.password, "pw")
        XCTAssertEqual(viewModel.items[1].status, .pending)
        XCTAssertFalse(viewModel.isProcessing)
        let report = try XCTUnwrap(viewModel.verification)
        XCTAssertEqual(report.fileName, "secret.pxenc")
        XCTAssertEqual(report.contents.originalFileName, "inside.jpg")
        XCTAssertTrue(report.message.contains("inside.jpg"))
        XCTAssertTrue(processor.receivedSettings.isEmpty, "Nothing was decrypted or written")
    }

    func testFailureMarksTheRowWithTheReason() async {
        viewModel.password = "pw"
        processor.failingFiles = [locked]

        await viewModel.verify(viewModel.items[1])?.value

        XCTAssertEqual(viewModel.items[1].status, .failed(message: EncryptionError.corruptedFile.localizedDescription))
        XCTAssertNil(viewModel.verification)
    }
}
