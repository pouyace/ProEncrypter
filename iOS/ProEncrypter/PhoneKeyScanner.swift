import SwiftUI
import VisionKit

/// Live camera scanning of a contact's key code (VisionKit). Calls `onKey` once, with the first
/// ProEncrypter key it sees; other QR codes in view are ignored.
struct PhoneKeyScanner: UIViewControllerRepresentable {
    let onKey: (String) -> Void

    /// Camera present and allowed, and the device can scan (A12 or later).
    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onKey: onKey) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onKey: (String) -> Void
        private var isDone = false

        init(onKey: @escaping (String) -> Void) { self.onKey = onKey }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            let messages = added.compactMap { item -> String? in
                if case .barcode(let code) = item { return code.payloadStringValue }
                return nil
            }
            guard !isDone, let key = KeyQRCode.keyText(inMessages: messages) else { return }
            isDone = true
            scanner.stopScanning()
            onKey(key)
        }
    }
}
