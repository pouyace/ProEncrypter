import SwiftUI

/// Dashed target that accepts files from Finder, plus a "Browse" fallback.
struct DropZoneView: View {
    let isCompact: Bool
    let onDrop: ([URL]) -> Void
    let onBrowse: () -> Void

    @State private var isTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isCompact { compactContent } else { fullContent }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isCompact ? 64 : 230)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .strokeBorder(
                    isTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: 2, dash: [8, 6])
                )
        )
        .scaleEffect(isTargeted && !reduceMotion ? 1.01 : 1)
        .animation(.easeOut(duration: 0.2), value: isTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            onDrop(urls)
            return !urls.isEmpty
        } isTargeted: { isTargeted = $0 }
    }

    private var fullContent: some View {
        VStack(spacing: 12) {
            Image(systemName: isTargeted ? "arrow.down.doc.fill" : "doc.badge.plus")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(Theme.accentGradient)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text("Drop files here")
                .font(.title3.weight(.semibold))
            Text("Images, movies, text, whole folders — anything. Encrypted .pxenc files are detected automatically.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Button("Browse…", action: onBrowse)
                .controlSize(.large)
        }
    }

    private var compactContent: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill")
                .font(.title2)
                .foregroundStyle(Theme.accentGradient)
                .accessibilityHidden(true)
            Text("Drop more files, or")
                .foregroundStyle(.secondary)
            Button("Browse…", action: onBrowse)
        }
    }
}
