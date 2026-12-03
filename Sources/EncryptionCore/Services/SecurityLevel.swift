import Foundation

/// How expensive it is to test one password guess. Higher levels make brute-force attacks
/// slower at the cost of a slightly longer wait when encrypting or decrypting.
///
/// The iteration count is written into every file's header, so files encrypted at any level
/// can always be decrypted, whatever the current setting.
public enum SecurityLevel: String, CaseIterable, Identifiable, Comparable, Sendable {
    case standard
    case high
    case maximum

    public var id: String { rawValue }

    public var iterations: UInt32 {
        switch self {
        case .standard: return KeyDerivationParameters.defaultIterations
        case .high: return 1_500_000
        case .maximum: return 4_000_000
        }
    }

    /// The strongest level a file with `iterations` PBKDF2 rounds meets; `nil` below `.standard`.
    public init?(iterations: UInt32) {
        guard let level = Self.allCases.last(where: { $0.iterations <= iterations }) else { return nil }
        self = level
    }

    /// Ordered by key-derivation cost, so "weaker than" reads naturally: `.standard < .high`.
    public static func < (lhs: SecurityLevel, rhs: SecurityLevel) -> Bool {
        lhs.iterations < rhs.iterations
    }

    public var title: String {
        switch self {
        case .standard: return String(localized: "Standard")
        case .high: return String(localized: "High")
        case .maximum: return String(localized: "Maximum")
        }
    }

    public var summary: String {
        switch self {
        case .standard: return String(localized: "Recommended. Fast, and strong with a good password.")
        case .high: return String(localized: "About 2.5× slower to brute-force.")
        case .maximum: return String(localized: "About 7× slower to brute-force. Unlocking takes a few seconds.")
        }
    }

    public var configuration: CryptoConfiguration {
        CryptoConfiguration(iterations: iterations)
    }
}
