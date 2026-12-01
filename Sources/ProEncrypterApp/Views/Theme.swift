import EncryptionCore
import SwiftUI

/// Central place for colours and shapes so every view looks consistent.
enum Theme {
    static let accentGradient = LinearGradient(
        colors: [Color(red: 0.42, green: 0.36, blue: 0.98), Color(red: 0.75, green: 0.32, blue: 0.95)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cornerRadius: CGFloat = 16
    static let cardPadding: CGFloat = 18

    static func color(for strength: PasswordStrength) -> Color {
        switch strength {
        case .empty: return .secondary
        case .weak: return .red
        case .fair: return .orange
        case .good: return .yellow
        case .strong: return .green
        }
    }

    static func color(for category: FileCategory) -> Color {
        switch category {
        case .image: return .pink
        case .movie: return .purple
        case .audio: return .orange
        case .text: return .blue
        case .archive: return .brown
        case .encrypted: return .indigo
        case .other: return .gray
        }
    }

    static func symbol(for category: FileCategory) -> String {
        switch category {
        case .image: return "photo.fill"
        case .movie: return "film.fill"
        case .audio: return "waveform"
        case .text: return "doc.text.fill"
        case .archive: return "archivebox.fill"
        case .encrypted: return "lock.doc.fill"
        case .other: return "doc.fill"
        }
    }
}

/// Frosted rounded panel used for every section of the window.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.cardPadding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.08))
            )
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

/// The big gradient call-to-action button.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .shadow(color: .purple.opacity(isEnabled ? 0.35 : 0), radius: 10, y: 4)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
