import CoreImage
import EncryptionCore
import XCTest
@testable import ProEncrypterApp

final class KeyQRCodeTests: XCTestCase {
    func testMyKeyCodeReadsBackAsTheSameKey() throws {
        let card = IdentityKey.generate().publicCard
        let code = try XCTUnwrap(KeyQRCode.image(for: card))

        XCTAssertEqual(KeyQRCode.keyText(in: CIImage(cgImage: code)), card.text)
    }

    func testAPhotoFileOfTheCodeIsRead() throws {
        let card = IdentityKey.generate().publicCard
        let code = try XCTUnwrap(KeyQRCode.image(for: card))
        let data = try XCTUnwrap(CIContext().pngRepresentation(
            of: CIImage(cgImage: code), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()
        ))

        XCTAssertEqual(KeyQRCode.keyText(inImageData: data), card.text)
    }

    func testOtherCodesAndPicturesAreNotKeys() {
        XCTAssertNil(KeyQRCode.keyText(inMessages: ["https://example.com", "WIFI:S:home;;"]))
        XCTAssertNil(KeyQRCode.keyText(inImageData: Data("not an image".utf8)))
        let key = IdentityKey.generate().publicCard.text
        XCTAssertEqual(KeyQRCode.keyText(inMessages: ["hello", key]), key)
    }
}
