import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class MultiSelectionTests: XCTestCase {
    private var viewModel: EncryptionViewModel!

    private let first = URL(fileURLWithPath: "/tmp/first.pxenc")
    private let photo = URL(fileURLWithPath: "/tmp/photo.jpg")
    private let second = URL(fileURLWithPath: "/tmp/second.pxenc")

    override func setUp() async throws {
        viewModel = EncryptionViewModel(
            processor: FakeFileProcessor(encryptedFiles: [first, second]),
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())),
            notifier: RecordingNotifier()
        )
        viewModel.add([first, photo, second])
    }

    private var selectedURLs: [URL] { viewModel.items.filter(viewModel.isSelected).map(\.url) }

    func testCommandClickTogglesRowsAndMovesFocus() {
        viewModel.select(viewModel.items[0])
        viewModel.select(viewModel.items[2], extending: true)
        XCTAssertEqual(selectedURLs, [first, second])
        XCTAssertEqual(viewModel.selectedItem?.url, second, "The last clicked row has focus")

        viewModel.select(viewModel.items[2], extending: true)
        XCTAssertEqual(selectedURLs, [first])
        XCTAssertEqual(viewModel.selectedItem?.url, first, "Focus falls back to a remaining row")
    }

    func testPlainClickAndArrowKeysCollapseTheSelection() {
        viewModel.select(viewModel.items[0])
        viewModel.select(viewModel.items[1], extending: true)
        viewModel.select(viewModel.items[2])
        XCTAssertEqual(selectedURLs, [second])

        viewModel.select(viewModel.items[0], extending: true)
        viewModel.moveSelection(by: 1)
        XCTAssertEqual(selectedURLs, [photo])
    }

    func testDeleteRemovesEverySelectedRow() {
        viewModel.select(viewModel.items[0])
        viewModel.select(viewModel.items[2], extending: true)
        viewModel.removeSelected()
        XCTAssertEqual(viewModel.items.map(\.url), [photo])
        XCTAssertEqual(selectedURLs, [photo])
    }

    func testPasswordChangeAppliesToTheSelectedEncryptedFiles() {
        viewModel.select(viewModel.items[0])
        viewModel.select(viewModel.items[1], extending: true)
        viewModel.select(viewModel.items[2], extending: true)

        XCTAssertEqual(viewModel.passwordChangeGroup(for: viewModel.items[2]).map(\.url), [first, second],
                       "The photo is selected but not encrypted")
    }

    func testPasswordChangeOutsideTheSelectionIsForThatFileOnly() {
        viewModel.select(viewModel.items[0])
        XCTAssertEqual(viewModel.passwordChangeGroup(for: viewModel.items[2]).map(\.url), [second])
    }
}
