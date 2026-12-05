import AVFoundation
import AVKit
import EncryptionCore
import PDFKit
import SwiftUI

/// A scrollable, zoomable PDF shown from an in-memory document.
struct PDFPreview: NSViewRepresentable {
    let document: PDFDocument

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = document
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

/// Play / pause and position for audio decoded from memory. Stops when the sheet closes.
struct AudioPreview: View {
    let player: AVAudioPlayer
    let fileName: String
    @State private var isPlaying = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "waveform")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(Theme.accentGradient)
                .symbolEffectIfAvailable(isActive: isPlaying)

            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                VStack(spacing: 6) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 320)
                    // Concatenated rather than interpolated: no bidi marks around the times.
                    Text(Self.clock(player.currentTime) + " / " + Self.clock(player.duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .onChange(of: player.isPlaying) { playing in
                    if !playing { isPlaying = false }
                }
            }

            Button(action: toggle) {
                Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill")
                    .frame(minWidth: 90)
            }
            .accessibilityHint(Text(verbatim: fileName))
        }
        .padding(24)
        .onDisappear {
            player.stop()
            player.currentTime = 0
        }
    }

    private var progress: Double {
        player.duration > 0 ? min(player.currentTime / player.duration, 1) : 0
    }

    private func toggle() {
        if player.isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if player.currentTime >= player.duration { player.currentTime = 0 }
            isPlaying = player.play()
        }
    }

    /// "1:05", in the interface locale's digits.
    static func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(0, seconds.rounded(.down))).formatted(.time(pattern: .minuteSecond))
    }
}

/// A video played from memory. Formats AVFoundation cannot play get a message instead.
struct VideoPreview: View {
    let video: InMemoryVideo
    @State private var player: AVPlayer?
    @State private var isUnplayable = false

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
            } else if isUnplayable {
                VStack(spacing: 10) {
                    Image(systemName: "film")
                        .font(.system(size: 42, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("This video format cannot be played here")
                        .font(.headline)
                    Text("It decrypted successfully — the password is correct. Decrypt the file to open it in another app.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                }
            } else {
                ProgressView()
            }
        }
        .task {
            let isPlayable = (try? await video.asset.load(.isPlayable)) ?? false
            if isPlayable {
                player = AVPlayer(playerItem: AVPlayerItem(asset: video.asset))
            } else {
                isUnplayable = true
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

private extension View {
    /// The animated waveform needs macOS 14; on 13 the symbol simply stays still.
    @ViewBuilder
    func symbolEffectIfAvailable(isActive: Bool) -> some View {
        if #available(macOS 14, *) {
            symbolEffect(.variableColor.iterative, isActive: isActive)
        } else {
            self
        }
    }
}
