import CoreImage
import CoreImage.CIFilterBuiltins
import EncryptionCore
import Foundation

/// A public key as a QR code, and back: shown under My Key so another device can scan it, and
/// read from a photo or screenshot when adding a contact. Only public keys ever go in a code.
enum KeyQRCode {
    /// A crisp code for `card`, `scale` pixels per module, with the quiet zone QR readers need.
    static func image(for card: PublicKeyCard, scale: CGFloat = 8) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(card.text.utf8)
        // "M" restores ~15% damage: enough for a screen photo, still a small code for 51 bytes.
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let margin = 4 * scale
        let framed = scaled
            .composited(over: CIImage(color: .white).cropped(to: scaled.extent.insetBy(dx: -margin, dy: -margin)))
        return CIContext().createCGImage(framed, from: framed.extent)
    }

    /// The first key found in the image's QR codes, as the text `ContactsModel.add` expects.
    static func keyText(in image: CIImage) -> String? {
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let messages = (detector?.features(in: image) ?? []).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        return keyText(inMessages: messages)
    }

    static func keyText(inImageData data: Data) -> String? {
        CIImage(data: data).flatMap(keyText(in:))
    }

    static func keyText(inImageAt url: URL) -> String? {
        CIImage(contentsOf: url).flatMap(keyText(in:))
    }

    /// Codes that are not ProEncrypter keys (a website, a Wi-Fi code) are skipped.
    static func keyText(inMessages messages: [String]) -> String? {
        messages.lazy.compactMap { try? PublicKeyCard(text: $0) }.first?.text
    }
}
