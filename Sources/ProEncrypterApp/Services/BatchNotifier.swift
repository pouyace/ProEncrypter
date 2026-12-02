import AppKit
import UserNotifications

/// Tells the user a run has finished. Abstracted so tests stay silent.
@MainActor
protocol BatchCompletionNotifying {
    func batchDidFinish(_ summary: BatchSummary)
}

/// Plays a sound after long runs and posts a notification when the app is in the background.
struct SystemBatchNotifier: BatchCompletionNotifying {
    /// Short runs finish while the user is still watching; only longer ones deserve a sound.
    static let soundThreshold: Duration = .seconds(3)

    /// Stateless, so it can be created anywhere (e.g. as a default argument).
    nonisolated init() {}

    func batchDidFinish(_ summary: BatchSummary) {
        if summary.duration >= Self.soundThreshold {
            NSSound(named: summary.failed > 0 ? "Basso" : "Glass")?.play()
        }
        // `NSApp` is nil in unit tests; notifications also need a real app bundle (not `swift run`).
        let isInBackground = !(NSApp?.isActive ?? true)
        guard isInBackground, Bundle.main.bundleIdentifier != nil else { return }
        postNotification(for: summary)
    }

    private func postNotification(for summary: BatchSummary) {
        let center = UNUserNotificationCenter.current()
        let title = summary.title
        let body = summary.body
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}
