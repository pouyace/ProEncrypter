import Foundation

/// A rough, dependency-free estimate of how hard a password is to guess.
public enum PasswordStrength: Int, Comparable, CaseIterable, Sendable {
    case empty, weak, fair, good, strong

    public static func < (lhs: PasswordStrength, rhs: PasswordStrength) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var title: String {
        switch self {
        case .empty: return ""
        case .weak: return String(localized: "Weak")
        case .fair: return String(localized: "Fair")
        case .good: return String(localized: "Good")
        case .strong: return String(localized: "Strong")
        }
    }

    /// Estimates strength from length and the size of the character pool used.
    public static func evaluate(_ password: String) -> PasswordStrength {
        guard !password.isEmpty else { return .empty }

        var poolSize = 0
        if password.contains(where: \.isLowercase) { poolSize += 26 }
        if password.contains(where: \.isUppercase) { poolSize += 26 }
        if password.contains(where: \.isNumber) { poolSize += 10 }
        if password.contains(where: { !$0.isLetter && !$0.isNumber }) { poolSize += 33 }

        let uniqueCharacters = Set(password).count
        let effectiveLength = Double(min(password.count, uniqueCharacters * 2))
        let entropyBits = effectiveLength * log2(Double(max(poolSize, 1)))

        switch entropyBits {
        case ..<35: return .weak
        case ..<60: return .fair
        case ..<80: return .good
        default: return .strong
        }
    }
}
