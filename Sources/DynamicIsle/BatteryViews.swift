import SwiftUI

/// A drawn battery outline whose fill tracks the charge level.
struct BatteryGlyph: View {
    let level: Double
    let color: Color
    var showsBolt = false
    /// Fill up from empty when the glyph appears, for the plugged-in alert.
    var animatesFill = false

    @StateObject private var appeared = Flag()

    var body: some View {
        let shownLevel = animatesFill && !appeared.value ? 0 : min(max(level, 0), 1)

        HStack(spacing: 1) {
            ZStack {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color)
                        .frame(width: max(0, (proxy.size.width - 4) * shownLevel))
                        .padding(2)
                }
                if showsBolt {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 1)
                }
            }
            RoundedRectangle(cornerRadius: 1)
                .fill(.white.opacity(0.45))
                .frame(width: 1.5, height: 4)
        }
        .frame(width: 26, height: 12)
        .onAppear {
            guard animatesFill else { return }
            withAnimation(.easeOut(duration: 1.2).delay(0.15)) { appeared.value = true }
        }
    }

    static func color(level: Double, isCharging: Bool, isLowPowerMode: Bool) -> Color {
        if isCharging { return .green }
        if level <= 0.1 { return .red }
        if level <= 0.2 { return .orange }
        if isLowPowerMode { return .yellow }
        return .white
    }
}

/// Header indicator in the expanded island: time remaining, percentage and glyph.
struct BatteryIndicator: View {
    @ObservedObject var model: BatteryModel

    var body: some View {
        if let percentage = model.percentage {
            HStack(spacing: 6) {
                if let remaining = remainingText {
                    Text(remaining)
                        .foregroundStyle(.white.opacity(0.5))
                }
                Text("\(percentage)%")
                    .monospacedDigit()
                BatteryGlyph(level: model.level,
                             color: BatteryGlyph.color(level: model.level, isCharging: model.isCharging,
                                                       isLowPowerMode: model.isLowPowerMode),
                             showsBolt: model.isCharging)
            }
            .font(.system(size: 12, weight: .medium))
            .help(model.isLowPowerMode ? "Low Power Mode is on" : "Battery")
        }
    }

    private var remainingText: String? {
        if model.isPluggedIn, let minutes = model.minutesToFull { return Self.format(minutes) + " to full" }
        if !model.isPluggedIn, let minutes = model.minutesToEmpty { return Self.format(minutes) + " left" }
        return nil
    }

    private static func format(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}

extension IslandActivity {
    static func battery(_ alert: BatteryAlert, level: Double) -> IslandActivity {
        let percentText = Text("\(Int((level * 100).rounded()))%").monospacedDigit()
        switch alert {
        case .pluggedIn:
            return IslandActivity {
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill").foregroundStyle(.green)
                    percentText
                }
            } trailing: {
                BatteryGlyph(level: level, color: .green, animatesFill: true)
            }
        case .unplugged:
            return IslandActivity {
                BatteryGlyph(level: level, color: BatteryGlyph.color(level: level, isCharging: false, isLowPowerMode: false))
            } trailing: {
                percentText
            }
        case .low(let threshold):
            let color: Color = threshold <= 10 ? .red : .orange
            return IslandActivity {
                BatteryGlyph(level: level, color: color)
            } trailing: {
                percentText.foregroundStyle(color)
            }
        case .fullyCharged:
            return IslandActivity {
                BatteryGlyph(level: 1, color: .green, showsBolt: true)
            } trailing: {
                Text("Charged").foregroundStyle(.green)
            }
        }
    }
}

/// A plain StateObject flag; the Command Line Tools toolchain can't expand the @State macro.
final class Flag: ObservableObject {
    @Published var value = false
}
