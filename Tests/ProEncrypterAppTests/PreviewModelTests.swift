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
        model = PreviewModel(previewer: previewer, openFile: { _ in })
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

    // MARK: - Archives

    private func showArchive() async {
        previewer.content = .archive(name: "Trip", entries: [
            ArchiveEntry(path: "a.jpg", byteCount: 3),
            ArchiveEntry(path: "docs/b.txt", byteCount: 5),
        ])
        await model.show(encrypted, password: "pw")?.value
    }

    func testArchivePreviewListsEntries() async {
        await showArchive()

        XCTAssertEqual(model.preview?.fileName, "Trip")
        guard case .archive(let entries) = model.preview?.content else {
            return XCTFail("Expected an archive listing")
        }
        XCTAssertEqual(entries.map(\.path), ["a.jpg", "docs/b.txt"])
        XCTAssertTrue(model.canExtract)
    }

    func testExtractRestoresChosenEntriesWithTheSamePassword() async {
        await showArchive()
        let folder = URL(fileURLWithPath: "/tmp/out", isDirectory: true)

        await model.extract(["docs"], into: folder)?.value

        XCTAssertEqual(previewer.extractions.map(\.selection), [["docs"]])
        XCTAssertEqual(previewer.extractions.map(\.password), ["pw"])
        XCTAssertEqual(model.extractedFolder, folder.appendingPathComponent("secret"))
        XCTAssertFalse(model.isExtracting)
    }

    func testExtractNeedsASelectionAndAnArchive() async {
        XCTAssertNil(model.extract(["a.jpg"], into: URL(fileURLWithPath: "/tmp")), "Nothing shown yet")
        await model.show(encrypted, password: "pw")?.value
        XCTAssertFalse(model.canExtract, "A single file is not an archive")
        await showArchive()
        XCTAssertNil(model.extract([], into: URL(fileURLWithPath: "/tmp")), "Empty selection")
    }

    func testFailedExtractShowsError() async {
        await showArchive()
        previewer.error = EncryptionError.noMatchingEntries

        await model.extract(["x"], into: URL(fileURLWithPath: "/tmp"))?.value

        XCTAssertEqual(model.errorMessage, EncryptionError.noMatchingEntries.localizedDescription)
        XCTAssertNil(model.extractedFolder)
    }

    func testOneEntryIsShownInPlaceOfTheListUntilBack() async {
        await showArchive()

        await model.previewEntry("docs/b.txt")?.value

        XCTAssertEqual(model.entryPreview?.fileName, "b.txt")
        guard case .text(let text) = model.entryPreview?.content else { return XCTFail("Expected text") }
        XCTAssertEqual(text, "inside")
        XCTAssertNil(model.loadingEntryPath)
        XCTAssertNotNil(model.preview, "The archive stays open behind it")

        model.closeEntryPreview()
        XCTAssertNil(model.entryPreview)
    }

    func testEntryPreviewNeedsAnOpenArchive() async {
        XCTAssertNil(model.previewEntry("a.jpg"))
        await model.show(encrypted, password: "pw")?.value
        XCTAssertNil(model.previewEntry("a.jpg"), "A single file has no entries")
    }

    func testSaveWritesTheShownBytesAndNotAnArchiveList() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PreviewSave-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        await model.show(encrypted, password: "pw")?.value
        let target = folder.appendingPathComponent("copy.txt")

        XCTAssertTrue(model.save(try XCTUnwrap(model.preview), to: target))
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "hello")

        await showArchive()
        XCTAssertFalse(model.save(try XCTUnwrap(model.preview), to: folder.appendingPathComponent("list")))
        XCTAssertFalse(model.save(FilePreview(fileName: "x.txt", data: Data("x".utf8)), to: folder.appendingPathComponent("missing/x.txt")))
        XCTAssertNotNil(model.errorMessage, "A failed write is reported")
    }

    func testOpenInDefaultAppHandsOverAPrivateCopy() async throws {
        let store = OpenedCopyStore(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("Opened-\(UUID().uuidString)", isDirectory: true)
        )
        defer { store.removeAll() }
        var opened: [URL] = []
        model = PreviewModel(previewer: previewer, openedCopies: store, openFile: { opened.append($0) })
        await model.show(encrypted, password: "pw")?.value

        XCTAssertTrue(model.openInDefaultApp(try XCTUnwrap(model.preview)))
        XCTAssertEqual(opened.map(\.lastPathComponent), ["notes.txt"])
        XCTAssertEqual(try String(contentsOf: opened[0], encoding: .utf8), "hello")

        model.removeOpenedCopies()
        XCTAssertFalse(FileManager.default.fileExists(atPath: opened[0].path))

        await showArchive()
        XCTAssertFalse(model.openInDefaultApp(try XCTUnwrap(model.preview)), "An archive list has no file to open")
        XCTAssertEqual(opened.count, 1)
    }

    func testOpenedCopiesGoWithThePreviewOnlyWhenChosen() async throws {
        let store = OpenedCopyStore(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("Opened-\(UUID().uuidString)", isDirectory: true)
        )
        defer { store.removeAll() }
        var removesOnClose = false
        model = PreviewModel(previewer: previewer, openedCopies: store, openFile: { _ in }, removesCopiesOnClose: { removesOnClose })

        await model.show(encrypted, password: "pw")?.value
        XCTAssertTrue(model.openInDefaultApp(try XCTUnwrap(model.preview)))
        model.dismiss()
        XCTAssertTrue(store.hasCopies, "Kept by default: the other app may still be editing")

        removesOnClose = true
        await model.show(encrypted, password: "pw")?.value
        model.dismiss()
        XCTAssertFalse(store.hasCopies, "The setting is read when the preview closes")
    }

    func testDismissForgetsTheArchive() async {
        await showArchive()
        await model.previewEntry("a.jpg")?.value

        model.dismiss()

        XCTAssertNil(model.preview)
        XCTAssertFalse(model.canExtract, "The password is not kept once the sheet closes")
        XCTAssertNil(model.entryPreview)
    }
}
