import UIKit

/// A haptic tap when a run ends: success, or a warning when something failed.
struct PhoneBatchNotifier: BatchCompletionNotifying {
    nonisolated init() {}

    func batchDidFinish(_ summary: BatchSummary) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(summary.failed > 0 ? .error : .success)
    }
}
