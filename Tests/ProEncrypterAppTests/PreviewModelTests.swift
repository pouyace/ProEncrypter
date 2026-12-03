import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class PreviewModelTests: XCTestCase {
    private var previewer: FakePreviewer!
    private var model: PreviewModel!

    private let encrypted = FileItem(url: URL(fileURLWithPath: "/tmp/secret.pxenc"), operation: .decrypt, byteCount: 10)
    private let plain = FileItem(url: URL(fileURLWithPath: "/tmp/photo.jpg"), operation: .encrypt, byteCount: 10)

    override func setUp() async throws {
        previewer = FakePreviewer()
        model = PreviewModel(previewer: previewer)
    }

    func testPreviewRequiresEncryptedItemAndPassword() {
        XCTAssertFalse(model.canPreview(encrypted, password: ""), "No password yet")
        XCTAssertFalse(model.canPreview(plain, password: "pw"), "Plain files have nothing to preview")
        XCTAssertTrue(model.canPreview(encrypted, password: "pw"))
    }

    func testSavedPasswordAllowsPreviewWithoutTyping() {
        var saved = encrypted
        saved.hasRememberedPassword = true
        XCTAssertTrue(model.canPreview(saved, password: ""))
    }

    func testSuccessfulPreviewIsPresented() async {
        await model.show(encrypted, password: "pw")?.value

        XCTAssertEqual(model.preview?.fileName, "notes.txt")
        XCTAssertNil(model.loadingItemID)
        XCTAssertEqual(previewer.requests, [encrypted.url])
    }

    func testFailedPreviewShowsError() async {
        previewer.error = EncryptionError.wrongPassword

        await model.show(encrypted, password: "bad")?.value

        XCTAssertNil(model.preview)
        XCTAssertEqual(model.errorMessage, EncryptionError.wrongPassword.localizedDescription)
    }

    func testOnlyOnePreviewAtATime() {
        let first = model.show(encrypted, password: "pw")
        XCTAssertNotNil(first)
        XCTAssertEqual(model.loadingItemID, encrypted.id)
        XCTAssertNil(model.show(encrypted, password: "pw"), "A second request while loading is ignored")
    }
}
