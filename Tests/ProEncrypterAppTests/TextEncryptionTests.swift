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
        let service = TextEncryptionService { _ in
            TextEncryptor(encryptor: FileEncryptor(configuration: CryptoConfiguration(chunkSize: 4096, iterations: 1_000)))
        }
        model = TextEncryptionModel(sealer: service, preferencesModel: preferences)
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
