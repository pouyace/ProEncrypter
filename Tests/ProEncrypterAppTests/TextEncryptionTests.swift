import EncryptionCore
import XCTest
@testable import ProEncrypterApp

/// The real service and engine, with few KDF iterations so the tests stay fast.
@MainActor
final class TextEncryptionModelTests: XCTestCase {
    private var preferences: PreferencesModel!
    private var model: TextEncryptionModel!

    override func setUp() async throws {
        preferences = PreferencesModel(store: PreferencesStore(defaults: .ephemeral()))
        let service = TextEncryptionService(makeEncryptor: { _, deriver in
            TextEncryptor(
                encryptor: FileEncryptor(configuration: CryptoConfiguration(chunkSize: 4096, iterations: 1_000), keyDeriver: deriver),
                decryptor: FileDecryptor(keyDeriver: deriver)
            )
        }, identity: { [identity] in identity })
        model = TextEncryptionModel(sealer: service, preferencesModel: preferences) { [unowned self] in self.keyfile }
    }

    private var keyfile: SelectedKeyfile?
    private let identity = IdentityKey.generate()

    func testAMessageForAPersonNeedsNoPasswordAndOpensWithTheirKey() async throws {
        model.input = "lunch at one?"
        XCTAssertFalse(model.canRun)
        model.recipients = [Contact(id: UUID(), name: "Me", keyText: identity.publicCard.text)]
        XCTAssertFalse(model.needsPassword)
        XCTAssertTrue(model.canRun)
        await model.run()?.value
        let block = try XCTUnwrap(model.result)
        XCTAssertTrue(TextEncryptor.isForRecipient(block))

        model.recipients = []
        model.contactName = { [identity] in $0 == identity.publicCard ? "Me" : nil }
        model.input = block
        XCTAssertEqual(model.mode, .decrypt)
        XCTAssertFalse(model.needsPassword, "a block sent to My Key opens without a password")
        XCTAssertNil(model.sender)
        await model.run()?.value
        XCTAssertEqual(model.result, "lunch at one?")
        XCTAssertEqual(model.sender, MessageSender(card: identity.publicCard, contactName: "Me"))
        model.input = "something else"
        XCTAssertNil(model.sender, "editing clears it with the result")
    }

    func testAMessageForSeveralPeopleGivesEachTheirOwnBlock() async throws {
        let ali = IdentityKey.generate()
        model.input = "lunch at one?"
        model.recipients = [
            Contact(id: UUID(), name: "Me", keyText: identity.publicCard.text),
            Contact(id: UUID(), name: "Ali", keyText: ali.publicCard.text),
        ]
        await model.run()?.value
        XCTAssertNil(model.result)
        XCTAssertEqual(model.blocksForPeople.map(\.name), ["Me", "Ali"])
        XCTAssertNotEqual(model.blocksForPeople[0].block, model.blocksForPeople[1].block)

        // Re-styling changes every block without encrypting again.
        let before = model.blocksForPeople
        model.style = .emoji
        XCTAssertEqual(model.blocksForPeople.count, 2)
        XCTAssertEqual(model.blocksForPeople[0].block.count < before[0].block.count, true)

        // My block opens for me (the test service's identity); Ali's does not.
        let mine = model.blocksForPeople[0].block
        let alis = model.blocksForPeople[1].block
        model.recipients = []
        model.input = mine
        await model.run()?.value
        XCTAssertEqual(model.result, "lunch at one?")
        model.input = alis
        await model.run()?.value
        XCTAssertNil(model.result)
        XCTAssertNotNil(model.errorMessage)
    }

    func testChangingTheRecipientsClearsTheBlocks() async {
        model.input = "hi"
        model.recipients = [
            Contact(id: UUID(), name: "Me", keyText: identity.publicCard.text),
            Contact(id: UUID(), name: "Again", keyText: IdentityKey.generate().publicCard.text),
        ]
        await model.run()?.value
        XCTAssertEqual(model.blocksForPeople.count, 2)
        model.recipients.removeLast()
        XCTAssertTrue(model.blocksForPeople.isEmpty, "they were sealed for the old choice")
    }

    func testABlockForSomeoneElseSaysSo() async throws {
        let stranger = TextEncryptionService(identity: { IdentityKey.generate() })
        let block = try await stranger.encrypt(
            "not yours", password: "", securityLevel: .standard, style: .words,
            keyfile: nil, recipient: IdentityKey.generate().publicCard
        )
        do {
            _ = try await stranger.decrypt(block, password: "", keyfile: nil)
            XCTFail("another key must not open it")
        } catch {
            XCTAssertEqual(error as? EncryptionError, .notEncryptedForYou)
        }
    }

    func testModeFollowsTheInput() {
        model.input = "see you at nine"
        XCTAssertEqual(model.mode, .encrypt)
        model.input = "here:\n" + TextArmor.wrap(Data([1, 2, 3]))
        XCTAssertEqual(model.mode, .decrypt)
    }

    func testNeedsTextAndPassword() {
        XCTAssertFalse(model.canRun)
        model.input = "hi"
        XCTAssertFalse(model.canRun)
        model.password = "pw"
        XCTAssertTrue(model.canRun)
    }

    func testEncryptThenPasteBackToDecrypt() async throws {
        model.input = "سلام — meet at nine"
        model.password = "pw"
        await model.run()?.value
        let block = try XCTUnwrap(model.result)
        XCTAssertTrue(TextArmor.containsBlock(block))
        XCTAssertFalse(model.isWorking)

        model.input = "Forwarded message:\n" + block
        XCTAssertNil(model.result, "Editing the input clears the old result")
        XCTAssertEqual(model.mode, .decrypt)
        await model.run()?.value

        XCTAssertEqual(model.result, "سلام — meet at nine")
        XCTAssertNil(model.errorMessage)
    }

    func testTheChosenStyleIsUsedRememberedAndRecognised() async throws {
        XCTAssertEqual(model.style, .block)
        model.input = "see you at nine"
        model.password = "pw"
        await model.run()?.value
        XCTAssertNotNil(model.result)

        let first = try XCTUnwrap(model.result)

        model.password = ""
        model.style = .emoji
        XCTAssertEqual(preferences.preferences.blockStyle, .emoji, "Remembered for next time")
        let disguised = try XCTUnwrap(model.result, "Re-written at once, without the password")
        XCTAssertEqual(BlockStyle.style(of: disguised), .emoji)
        XCTAssertEqual(BlockStyle.container(in: disguised), BlockStyle.container(in: first), "Same encryption, other look")
        model.password = "pw"

        model.input = disguised
        XCTAssertEqual(model.mode, .decrypt, "A disguised block is recognised on paste")
        await model.run()?.value
        XCTAssertEqual(model.result, "see you at nine")
    }

    func testWrongPasswordShowsAnError() async throws {
        model.input = "secret"
        model.password = "right"
        await model.run()?.value
        model.input = try XCTUnwrap(model.result)
        model.password = "wrong"

        await model.run()?.value

        XCTAssertNil(model.result)
        XCTAssertEqual(model.errorMessage, EncryptionError.wrongPassword.localizedDescription)
    }

    func testKeyfileIsNeededToReadABlockSealedWithIt() async throws {
        keyfile = SelectedKeyfile(url: URL(fileURLWithPath: "/tmp/my.key"), keyfile: Keyfile(digest: Data(repeating: 9, count: 32)))
        model.input = "two factors"
        model.password = "pw"
        await model.run()?.value
        let block = try XCTUnwrap(model.result)

        keyfile = nil
        model.input = block
        await model.run()?.value
        XCTAssertNil(model.result, "The password alone is not enough")
        XCTAssertNotNil(model.errorMessage)

        keyfile = SelectedKeyfile(url: URL(fileURLWithPath: "/tmp/my.key"), keyfile: Keyfile(digest: Data(repeating: 9, count: 32)))
        model.input = block + "\n"
        await model.run()?.value
        XCTAssertEqual(model.result, "two factors")
    }

    func testDismissForgetsEverything() async {
        model.present()
        model.input = "secret"
        model.password = "pw"
        await model.run()?.value
        XCTAssertNotNil(model.result)

        model.dismiss()

        XCTAssertFalse(model.isPresented)
        XCTAssertEqual(model.input, "")
        XCTAssertEqual(model.password, "")
        XCTAssertNil(model.result)
    }
}

/// "Copy as Text Block" on a row, and "Save as File" in the text window, which undoes it.
@MainActor
final class FileTextBlockFlowTests: XCTestCase {
    private var folder: URL!
    private var preferences: PreferencesModel!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("FileTextBlockFlowTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        preferences = PreferencesModel(store: PreferencesStore(defaults: .ephemeral()))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func encryptedNote() throws -> URL {
        let note = folder.appendingPathComponent("note.txt")
        try Data("meet at nine".utf8).write(to: note)
        return try FileEncryptor(configuration: CryptoConfiguration(chunkSize: 64, iterations: 1_000))
            .encrypt(fileAt: note, into: folder, password: "pw")
    }

    func testOnlyEncryptedFilesOfARowAreCopiedAsBlocks() throws {
        let encrypted = try encryptedNote()
        let plain = folder.appendingPathComponent("note.txt")
        let viewModel = EncryptionViewModel(
            processor: FakeFileProcessor(encryptedFiles: [encrypted]),
            preferencesModel: preferences,
            notifier: RecordingNotifier()
        )
        viewModel.add([encrypted, plain])
        let (waiting, toEncrypt) = (viewModel.items[0], viewModel.items[1])

        XCTAssertEqual(viewModel.encryptedFile(of: waiting), encrypted)
        XCTAssertTrue(viewModel.canCopyAsTextBlock(waiting))
        XCTAssertEqual(try TextArmor.unwrap(try XCTUnwrap(viewModel.textBlock(for: waiting))), try Data(contentsOf: encrypted))

        XCTAssertNil(viewModel.encryptedFile(of: toEncrypt), "Not encrypted yet")
        XCTAssertFalse(viewModel.canCopyAsTextBlock(toEncrypt))
        XCTAssertNil(viewModel.textBlock(for: toEncrypt))
    }

    func testSaveAsFileWritesTheBlockToTheResultsFolderAndHandsItOn() throws {
        let block = try TextArmor.block(forEncryptedFileAt: try encryptedNote())
        let results = folder.appendingPathComponent("results", isDirectory: true)
        try FileManager.default.createDirectory(at: results, withIntermediateDirectories: true)
        preferences.preferences.outputDirectory = results
        let model = TextEncryptionModel(preferencesModel: preferences)
        var saved: [URL] = []
        model.onBlockSaved = { saved.append($0) }

        model.input = "plain words"
        XCTAssertNil(model.saveBlockAsFile(), "Only a pasted block can be saved")

        model.input = "From Sara:\n" + block
        model.password = "typed"
        let url = try XCTUnwrap(model.saveBlockAsFile())
        XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, results.standardizedFileURL)
        XCTAssertEqual(url.pathExtension, "pxenc")
        XCTAssertEqual(saved, [url])
        XCTAssertEqual(model.input, "", "The window is cleared, like Done")
        XCTAssertEqual(model.password, "")
    }

    func testABrokenBlockReportsAnErrorAndSavesNothing() throws {
        preferences.preferences.outputDirectory = folder
        let model = TextEncryptionModel(preferencesModel: preferences)
        model.input = TextArmor.wrap(Data("not a container".utf8))
        XCTAssertNil(model.saveBlockAsFile())
        XCTAssertEqual(model.errorMessage, EncryptionError.notAnEncryptedFile.localizedDescription)
        XCTAssertFalse(model.input.isEmpty, "Kept, so it can be fixed")
    }
}
