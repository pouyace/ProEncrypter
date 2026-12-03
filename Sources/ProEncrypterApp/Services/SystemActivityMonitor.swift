import AppKit

/// Turns the OS's idle-relevant events into two callbacks: a periodic tick, and "the user has
/// stepped away" (screen locked, display or Mac going to sleep, fast user switching).
///
/// A thin adapter on purpose — the decisions live in `EncryptionViewModel`, where they are tested.
@MainActor
final class SystemActivityMonitor {
    typealias Handler = @MainActor @Sendable () -> Void

    private let tickInterval: TimeInterval
    private let onTick: Handler
    private let onLock: Handler
    private var timer: Timer?
    private var observations: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    init(tickInterval: TimeInterval = 15, onTick: @escaping Handler, onLock: @escaping Handler) {
        self.tickInterval = tickInterval
        self.onTick = onTick
        self.onLock = onLock
    }

    func start() {
        guard timer == nil else { return }
        let onTick = onTick
        timer = Timer.scheduledTimer(withTimeInterval: tickInterval, repeats: true) { _ in
            Task { @MainActor in onTick() }
        }

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ] {
            observe(name, in: workspace)
        }
        // Not public API constant, but the long-standing name the screen-lock posts.
        observe(Notification.Name("com.apple.screenIsLocked"), in: DistributedNotificationCenter.default())
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        observations.forEach { $0.center.removeObserver($0.token) }
        observations.removeAll()
    }

    private func observe(_ name: Notification.Name, in center: NotificationCenter) {
        let onLock = onLock
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            Task { @MainActor in onLock() }
        }
        observations.append((center, token))
    }
}
