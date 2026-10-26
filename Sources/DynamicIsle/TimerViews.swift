import SwiftUI

/// The Timer page of the expanded island: countdown and controls on the left, quick starts on the right.
struct TimerPanel: View {
    @ObservedObject var model: TimerModel
    var quickStartWidth: CGFloat = 250

    var body: some View {
        HStack(spacing: 10) {
            countdown
            quickStart.frame(width: quickStartWidth)
        }
    }

    private var countdown: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let remaining = model.remaining(at: context.date)
            let progress = model.duration > 0 ? remaining / model.duration : 0

            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.25), value: progress)
                    Image(systemName: "timer")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(model.isActive ? .orange : .white.opacity(0.4))
                }
                .frame(width: 64, height: 64)

                VStack(alignment: .leading, spacing: 8) {
                    Text(model.isActive ? TimerModel.format(remaining) : "No timer")
                        .font(.system(size: model.isActive ? 30 : 20, weight: .semibold).monospacedDigit())
                        .foregroundStyle(model.isActive ? .white : .white.opacity(0.45))
                        .contentTransition(.numericText(countsDown: true))
                    controls
                }
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 8) {
            switch model.state {
            case .idle:
                PillButton(title: "Start \(model.customMinutes) min", systemImage: "play.fill", tint: .orange) {
                    model.start(minutes: model.customMinutes)
                }
            case .running:
                PillButton(title: "Pause", systemImage: "pause.fill", tint: .orange, action: model.pause)
                PillButton(title: "Cancel", systemImage: "xmark", tint: .white, action: model.cancel)
            case .paused:
                PillButton(title: "Resume", systemImage: "play.fill", tint: .orange, action: model.resume)
                PillButton(title: "Cancel", systemImage: "xmark", tint: .white, action: model.cancel)
            }
        }
    }

    private var quickStart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Quick start")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 6) {
                ForEach(TimerModel.presetMinutes, id: \.self) { minutes in
                    PillButton(title: "\(minutes)m", tint: .white) { model.start(minutes: minutes) }
                }
            }
            HStack(spacing: 6) {
                PillButton(systemImage: "minus", tint: .white) {
                    model.customMinutes = max(1, model.customMinutes - (model.customMinutes > 10 ? 5 : 1))
                }
                Text("\(model.customMinutes) min")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .frame(minWidth: 52)
                PillButton(systemImage: "plus", tint: .white) {
                    model.customMinutes = min(180, model.customMinutes + (model.customMinutes >= 10 ? 5 : 1))
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
    }
}

/// A small capsule button with a hover highlight.
struct PillButton: View {
    var title: String?
    var systemImage: String?
    var tint: Color
    var height: CGFloat = 24
    let action: () -> Void

    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage) }
                if let title { Text(title) }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, title == nil ? 7 : 10)
            .frame(height: height)
            .background(Capsule().fill(tint.opacity(hover.isHovered ? 0.28 : 0.16)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hover.isHovered)
    }
}

/// Collapsed live activity for a running timer: icon on the left, countdown on the right.
struct TimerWings: View {
    @ObservedObject var model: TimerModel
    let wingWidth: CGFloat
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        IslandWings(wingWidth: wingWidth, notchWidth: notchWidth, height: height) {
            Image(systemName: model.isRunning ? "timer" : "pause.circle")
                .foregroundStyle(.orange)
        } trailing: {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                Text(TimerModel.format(model.remaining(at: context.date)))
                    .monospacedDigit()
                    .foregroundStyle(model.isRunning ? .orange : .orange.opacity(0.6))
            }
        }
        .font(.system(size: 12, weight: .semibold))
    }
}

extension IslandActivity {
    /// Shown when a timer ends: larger, pulsing, and dismissed by hovering the island.
    static func timerFinished() -> IslandActivity {
        IslandActivity(duration: .seconds(30), wingWidth: 84, isProminent: true) {
            Image(systemName: "timer")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.orange)
                .phaseAnimator([false, true]) { content, pulse in
                    content.scaleEffect(pulse ? 1.25 : 0.9)
                } animation: { _ in .easeInOut(duration: 0.5) }
        } trailing: {
            Text("Done")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.orange)
                .phaseAnimator([false, true]) { content, pulse in
                    content.opacity(pulse ? 1 : 0.5)
                } animation: { _ in .easeInOut(duration: 0.5) }
        }
    }
}
