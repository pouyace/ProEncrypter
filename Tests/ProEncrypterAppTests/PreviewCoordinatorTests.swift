import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class PreviewCoordinatorTests: XCTestCase {
    private var viewModel: EncryptionViewModel!
    private var previewer: FakePreviewer!
    private var previewModel: PreviewModel!

    private let locked = URL(fileURLWithPath: "/tmp/secret.pxenc")
    private let photo = URL(fileURLWithPath: "/tmp/photo.jpg")

    override func setUp() async throws {
        viewModel = EncryptionViewModel(
            processor: FakeFileProcessor(encryptedFiles: [locked]),
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())),
            notifier: RecordingNotifier()
        )
        previewer = FakePreviewer()
        previewModel = PreviewModel(previewer: previewer, openFile: { _ in })
        viewModel.add([photo, locked])
    }

    func testNothingSelectedMeansNoPreview() {
        viewModel.password = "pw"
        XCTAssertNil(viewModel.selectedItem)
        XCTAssertFalse(PreviewCoordinator.previewSelection(viewModel: viewModel, previewModel: previewModel))
    }

    func testSelectedEncryptedFileIsPreviewedWithTheTypedPassword() async {
        viewModel.password = "pw"
        viewModel.select(viewModel.items[1])
        XCTAssertTrue(PreviewCoordinator.canPreviewSelection(viewModel: viewModel, previewModel: previewModel))

        XCTAssertTrue(PreviewCoordinator.previewSelection(viewModel: viewModel, previewModel: previewModel))
        while previewModel.loadingItemID != nil { await Task.yield() }

        XCTAssertEqual(previewer.requests, [locked])
        XCTAssertNotNil(previewModel.preview)
    }

    func testPlainFilesAndMissingPasswordsAreNotPreviewed() {
        viewModel.select(viewModel.items[1])
        XCTAssertFalse(PreviewCoordinator.canPreviewSelection(viewModel: viewModel, previewModel: previewModel), "No password")

        viewModel.password = "pw"
        viewModel.select(viewModel.items[0])
        XCTAssertFalse(PreviewCoordinator.canPreviewSelection(viewModel: viewModel, previewModel: previewModel), "Plain file")
        XCTAssertTrue(previewer.requests.isEmpty)
    }

    func testArrowKeysMoveTheSelectionWithinBounds() {
        viewModel.moveSelection(by: 1)
        XCTAssertEqual(viewModel.selectedItem?.url, photo, "Down with nothing selected starts at the top")
        viewModel.moveSelection(by: 1)
        XCTAssertEqual(viewModel.selectedItem?.url, locked)
        viewModel.moveSelection(by: 1)
        XCTAssertEqual(viewModel.selectedItem?.url, locked, "Stays on the last row")
        viewModel.moveSelection(by: -5)
        XCTAssertEqual(viewModel.selectedItem?.url, photo, "Stays on the first row")
    }

    func testDeleteRemovesTheSelectedRowAndSelectsTheNextOne() {
        viewModel.select(viewModel.items[0])
        viewModel.removeSelected()
        XCTAssertEqual(viewModel.items.map(\.url), [locked])
        XCTAssertEqual(viewModel.selectedItem?.url, locked)

        viewModel.removeSelected()
        XCTAssertTrue(viewModel.items.isEmpty)
        XCTAssertNil(viewModel.selectedItemID)
    }

    func testWeakerFilesAreFlaggedForUpgrade() {
        var item = viewModel.items[1]
        XCTAssertFalse(item.isWeaker(than: .maximum), "Unknown level: no claim")
        item.securityLevel = .standard
        XCTAssertTrue(item.isWeaker(than: .high))
        XCTAssertFalse(item.isWeaker(than: .standard))
    }

    func testRemovingTheSelectedRowClearsTheSelection() {
        viewModel.select(viewModel.items[0])
        viewModel.remove(viewModel.items[0])
        XCTAssertNil(viewModel.selectedItem)
    }
}
