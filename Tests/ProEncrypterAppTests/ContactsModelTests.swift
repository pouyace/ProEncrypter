import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class ContactsModelTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = .ephemeral()
    }

    func testAddingSortsSavesAndReloads() throws {
        let model = ContactsModel(store: ContactStore(defaults: defaults))
        let sara = IdentityKey.generate().publicCard
        try model.add(name: "  Sara ", keyText: "Hi, my key: " + sara.text)
        try model.add(name: "Ali", keyText: IdentityKey.generate().publicCard.text)

        XCTAssertEqual(model.contacts.map(\.name), ["Ali", "Sara"])
        XCTAssertEqual(model.contacts[1].card, sara)
        XCTAssertEqual(model.contacts[1].keyText, sara.text, "Only the key line is kept")
        XCTAssertEqual(ContactsModel(store: ContactStore(defaults: defaults)).contacts, model.contacts)
    }

    func testMistakesAreRefused() throws {
        let own = IdentityKey.generate().publicCard
        let model = ContactsModel(store: ContactStore(defaults: defaults)) { own }
        let sara = IdentityKey.generate().publicCard
        try model.add(name: "Sara", keyText: sara.text)

        XCTAssertThrowsError(try model.add(name: " ", keyText: sara.text)) { XCTAssertEqual($0 as? ContactsModel.AddError, .emptyName) }
        XCTAssertThrowsError(try model.add(name: "S", keyText: sara.text)) { XCTAssertEqual($0 as? ContactsModel.AddError, .alreadyAdded(name: "Sara")) }
        XCTAssertThrowsError(try model.add(name: "Me", keyText: own.text)) { XCTAssertEqual($0 as? ContactsModel.AddError, .ownKey) }
        XCTAssertThrowsError(try model.add(name: "X", keyText: "no key")) { XCTAssertEqual($0 as? EncryptionError, .invalidPublicKey) }
        XCTAssertEqual(model.contacts.count, 1)
    }

    func testRenameAndRemove() throws {
        let model = ContactsModel(store: ContactStore(defaults: defaults))
        let contact = try model.add(name: "Sara", keyText: IdentityKey.generate().publicCard.text)
        model.rename(contact, to: "Sara (work)")
        XCTAssertEqual(model.contacts.first?.name, "Sara (work)")
        model.rename(contact, to: "  ")
        XCTAssertEqual(model.contacts.first?.name, "Sara (work)", "A blank name is ignored")
        model.remove(contact)
        XCTAssertTrue(ContactsModel(store: ContactStore(defaults: defaults)).contacts.isEmpty)
    }

    func testTheFingerprintIsShownBeforeSaving() {
        let card = IdentityKey.generate().publicCard
        XCTAssertEqual(ContactsModel.fingerprint(of: "see " + card.text), card.fingerprint)
        XCTAssertNil(ContactsModel.fingerprint(of: "nothing"))
    }
}
