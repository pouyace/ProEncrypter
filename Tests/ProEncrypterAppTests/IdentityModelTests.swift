import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class IdentityModelTests: XCTestCase {
    func testTheKeyIsMadeOnceAndKept() throws {
        let vault = InMemoryPasswordVault()
        let first = IdentityModel(vault: vault)
        first.load()
        let card = try XCTUnwrap(first.card)
        XCTAssertNil(first.errorMessage)

        let later = IdentityModel(vault: vault)
        later.load()
        XCTAssertEqual(later.card, card, "The same key on the next launch")
        XCTAssertEqual(later.shareText?.hasSuffix(card.text), true)
    }

    func testADamagedKeyIsReportedNotReplaced() {
        let vault = InMemoryPasswordVault()
        try? vault.save("not base64 !", for: IdentityModel.account)
        let model = IdentityModel(vault: vault)
        model.load()
        XCTAssertNil(model.card)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(vault.password(for: IdentityModel.account), "not base64 !", "Never overwritten")
    }
}
