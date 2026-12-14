import Foundation

/// The outcome of one processing run, phrased for a notification.
struct BatchSummary: Equatable {
    var encrypted = 0
    var decrypted = 0
    /// Files re-encrypted at a stronger level; they stay encrypted, so they are counted apart.
    var upgraded = 0
    var failed = 0
    var cancelled = 0
    var duration: Duration = .zero

    init(
        encrypted: Int = 0,
        decrypted: Int = 0,
        upgraded: Int = 0,
        failed: Int = 0,
        cancelled: Int = 0,
        duration: Duration = .zero
    ) {
        self.encrypted = encrypted
        self.decrypted = decrypted
        self.upgraded = upgraded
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

    var succeeded: Int { encrypted + decrypted + upgraded }

    var title: String {
        if failed > 0 { return failed == 1 ? String(localized: "Finished with 1 error") : String(localized: "Finished with \(failed) errors") }
        if succeeded == 0 && cancelled > 0 { return String(localized: "Cancelled") }
        return String(localized: "All done")
    }

    var body: String {
        var parts: [String] = []
        if encrypted > 0 { parts.append(String(localized: "\(Self.files(encrypted)) encrypted")) }
        if decrypted > 0 { parts.append(String(localized: "\(Self.files(decrypted)) decrypted")) }
        if upgraded > 0 { parts.append(String(localized: "\(Self.files(upgraded)) upgraded")) }
        if failed > 0 { parts.append(String(localized: "\(failed) failed")) }
        if cancelled > 0 { parts.append(String(localized: "\(cancelled) cancelled")) }
        guard !parts.isEmpty else { return String(localized: "Nothing was processed.") }
        let separator = String(localized: "list.separator", defaultValue: ", ")
        return parts.joined(separator: separator) + "."
    }

    private static func files(_ count: Int) -> String {
        count == 1 ? String(localized: "1 file") : String(localized: "\(count) files")
    }
}

/// How one unit of work in a run ended.
enum RunOutcome: Equatable {
    case succeeded, failed, cancelled
}

extension BatchSummary {
    /// Counts one outcome; a success goes into the counter chosen by `success`.
    mutating func record(_ outcome: RunOutcome, as success: WritableKeyPath<BatchSummary, Int>) {
        switch outcome {
        case .succeeded: self[keyPath: success] += 1
        case .failed: failed += 1
        case .cancelled: cancelled += 1
        }
    }
}
