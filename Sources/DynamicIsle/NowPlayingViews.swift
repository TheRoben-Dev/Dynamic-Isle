import SwiftUI

// MARK: - Expanded card

struct NowPlayingCard: View {
    @ObservedObject var model: NowPlayingModel
    /// Fixed accent from settings, or nil to use white.
    var accent: Color?

    var body: some View {
        Group {
            if model.info != nil {
                HStack(spacing: 14) {
                    Button(action: model.activateSourceApp) {
                        ArtworkView(image: model.artwork, size: 64, cornerRadius: 12)
                    }
                    .buttonStyle(.plain)
                    .help("Open the player")

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.title)
                                    .font(.system(size: 13, weight: .semibold))
                                Text(model.artist)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .lineLimit(1)
                            Spacer(minLength: 4)
                            PlaybackControls(model: model)
                        }
                        ProgressRow(model: model, accent: accent ?? .white.opacity(0.85))
                    }
                }
                .padding(12)
            } else {
                Label("Nothing playing", systemImage: "music.note")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
    }
}

private struct PlaybackControls: View {
    @ObservedObject var model: NowPlayingModel

    var body: some View {
        HStack(spacing: 2) {
            Button(action: model.previousTrack) { Image(systemName: "backward.fill") }
            Button(action: model.togglePlayPause) {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
                    .contentTransition(.symbolEffect(.replace))
            }
            Button(action: model.nextTrack) { Image(systemName: "forward.fill") }
        }
        .font(.system(size: 14))
        .buttonStyle(HoverButtonStyle())
    }
}

private struct ProgressRow: View {
    @ObservedObject var model: NowPlayingModel
    let accent: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let elapsed = model.elapsed(at: context.date)
            let duration = model.duration
            let progress = duration > 0 ? elapsed / duration : 0

            VStack(spacing: 4) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.15))
                        Capsule().fill(accent)
                            .frame(width: proxy.size.width * progress)
                    }
                    .frame(height: 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { location in
                        guard duration > 0 else { return }
                        model.seek(to: duration * min(max(location.x / proxy.size.width, 0), 1))
                    }
                }
                .frame(height: 10)
                .animation(.linear(duration: 0.5), value: progress)

                HStack {
                    Text(Self.format(elapsed))
                    Spacer()
                    Text("-" + Self.format(max(0, duration - elapsed)))
                }
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    private static func format(_ time: TimeInterval) -> String {
        let seconds = Int(time.rounded(.down))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverButton(configuration: configuration)
    }

    private struct HoverButton: View {
        let configuration: Configuration
        // A StateObject rather than @State: with the Command Line Tools toolchain, @State's macro plugin is unavailable.
        @StateObject private var hover = HoverState()

        var body: some View {
            configuration.label
                .frame(width: 30, height: 30)
                .background(Circle().fill(.white.opacity(hover.isHovered ? 0.14 : 0)))
                .scaleEffect(configuration.isPressed ? 0.88 : 1)
                .contentShape(Circle())
                .onHover { hover.isHovered = $0 }
                .animation(.easeOut(duration: 0.12), value: hover.isHovered)
                .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
        }
    }
}

// MARK: - Shared pieces

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.12)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.4))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: - Collapsed live activity

/// Artwork on the left and an equalizer on the right, both outside the physical notch.
struct NowPlayingWings: View {
    @ObservedObject var model: NowPlayingModel
    let accent: Color
    let wingWidth: CGFloat
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        IslandWings(wingWidth: wingWidth, notchWidth: notchWidth, height: height) {
            ArtworkView(image: model.artwork, size: 20, cornerRadius: 5)
        } trailing: {
            EqualizerBars(isPlaying: model.isPlaying, color: accent)
                .frame(width: 18, height: 14)
        }
    }
}

/// Four bouncing bars. Driven by Core Animation keyframes, which run in the render server,
/// so a playing track costs the app next to no CPU (a SwiftUI timeline here cost ~10%).
struct EqualizerBars: NSViewRepresentable {
    let isPlaying: Bool
    let color: Color

    func makeNSView(context: Context) -> BarsView {
        BarsView()
    }

    func updateNSView(_ view: BarsView, context: Context) {
        view.update(isPlaying: isPlaying, color: NSColor(color))
    }

    final class BarsView: NSView {
        private static let barCount = 4
        private static let spacing: CGFloat = 2
        /// Each bar cycles through its own levels at its own pace so they never line up.
        private static let levels: [[CGFloat]] = [
            [0.35, 1.0, 0.5, 0.85, 0.3],
            [0.8, 0.4, 1.0, 0.45, 0.7],
            [0.5, 0.9, 0.3, 1.0, 0.55],
            [0.95, 0.35, 0.75, 0.4, 0.9],
        ]
        private static let durations: [CFTimeInterval] = [1.1, 0.9, 1.3, 1.0]
        private static let pausedLevel: CGFloat = 0.2

        private var bars: [CALayer] = []
        private var isPlaying: Bool?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            bars = (0..<Self.barCount).map { _ in
                let bar = CALayer()
                bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                layer?.addSublayer(bar)
                return bar
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func layout() {
            super.layout()
            let width = (bounds.width - Self.spacing * CGFloat(Self.barCount - 1)) / CGFloat(Self.barCount)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (index, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
                bar.position = CGPoint(x: CGFloat(index) * (width + Self.spacing) + width / 2, y: bounds.midY)
                bar.cornerRadius = width / 2
            }
            CATransaction.commit()
        }

        func update(isPlaying: Bool, color: NSColor) {
            bars.forEach { $0.backgroundColor = color.cgColor }
            guard isPlaying != self.isPlaying else { return }
            self.isPlaying = isPlaying

            for (index, bar) in bars.enumerated() {
                if isPlaying {
                    let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                    animation.values = Self.levels[index] + [Self.levels[index][0]]
                    animation.duration = Self.durations[index]
                    animation.repeatCount = .infinity
                    animation.calculationMode = .cubic
                    bar.add(animation, forKey: "bounce")
                } else {
                    let current = bar.presentation()?.value(forKeyPath: "transform.scale.y") as? CGFloat ?? 1
                    bar.removeAnimation(forKey: "bounce")
                    let settle = CABasicAnimation(keyPath: "transform.scale.y")
                    settle.fromValue = current
                    settle.toValue = Self.pausedLevel
                    settle.duration = 0.25
                    bar.add(settle, forKey: "settle")
                }
                bar.transform = CATransform3DMakeScale(1, isPlaying ? 1 : Self.pausedLevel, 1)
            }
        }
    }
}
