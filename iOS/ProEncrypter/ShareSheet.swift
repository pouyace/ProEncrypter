import UIKit

/// The system share sheet ("Save to Files", AirDrop, Mail, "Open in…").
///
/// Presented from UIKit on top of whatever is showing, so it works from the main screen and from
/// inside the preview sheet alike, without SwiftUI sheet bookkeeping in every view.
@MainActor
enum ShareSheet {
    static func present(_ items: [Any]) {
        guard !items.isEmpty, let top = topViewController() else { return }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // On iPad the sheet is a popover and needs an anchor.
        if let popover = controller.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        top.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
