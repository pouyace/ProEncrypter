import Foundation

/// The outcome of one processing run, phrased for a notification.
struct BatchSummary: Equatable {
    var encrypted = 0
    var decrypted = 0
    var failed = 0
    var cancelled = 0
    var duration: Duration = .zero

    init(encrypted: Int = 0, decrypted: Int = 0, failed: Int = 0, cancelled: Int = 0, duration: Duration = .zero) {
        self.encrypted = encrypted
        self.decrypted = decrypted
        self.failed = failed
        self.cancelled = cancelled
        self.duration = duration
    }

    init(items: [FileItem], duration: Duration) {
        self.duration = duration
        for item in items {
            switch item.status {
            case .completed:
                if item.operation == .encrypt { encrypted += 1 } else { decrypted += 1 }
            case .failed: failed += 1
            case .cancelled: cancelled += 1
            case .pending, .processing: continue
            }
        }
    }

    var succeeded: Int { encrypted + decrypted }

    var title: String {
        if failed > 0 { return failed == 1 ? "Finished with 1 error" : "Finished with \(failed) errors" }
        if succeeded == 0 && cancelled > 0 { return "Cancelled" }
        return "All done"
    }

    var body: String {
        var parts: [String] = []
        if encrypted > 0 { parts.append("\(Self.files(encrypted)) encrypted") }
        if decrypted > 0 { parts.append("\(Self.files(decrypted)) decrypted") }
        if failed > 0 { parts.append("\(failed) failed") }
        if cancelled > 0 { parts.append("\(cancelled) cancelled") }
        return parts.isEmpty ? "Nothing was processed." : parts.joined(separator: ", ") + "."
    }

    private static func files(_ count: Int) -> String {
        count == 1 ? "1 file" : "\(count) files"
    }
}
