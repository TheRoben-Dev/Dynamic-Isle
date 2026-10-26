import SwiftUI

// Building blocks for the settings window, styled after System Settings:
// coloured icon badges, rounded card sections and roomy rows.

extension SettingsPane {
    var title: String {
        switch self {
        case .general: "General"
        case .widgets: "Widgets"
        case .appearance: "Appearance"
        case .behavior: "Behavior"
        case .about: "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: "Startup and where the island appears."
        case .widgets: "Choose what lives in your island, and tune each widget."
        case .appearance: "Size, color and motion."
        case .behavior: "How the island responds to your pointer."
        case .about: ""
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape.fill"
        case .widgets: "square.grid.2x2.fill"
        case .appearance: "paintbrush.fill"
        case .behavior: "cursorarrow.motionlines"
        case .about: "info.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: .gray
        case .widgets: .blue
        case .appearance: .purple
        case .behavior: .orange
        case .about: .teal
        }
    }
}

/// A white symbol on a rounded, gently graded colour tile.
struct IconBadge: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .shadow(color: color.opacity(0.25), radius: 1, y: 0.5)
    }
}

/// Large badge, title and subtitle at the top of each pane.
struct PaneHeader: View {
    let pane: SettingsPane

    var body: some View {
        HStack(spacing: 14) {
            IconBadge(systemImage: pane.systemImage, color: pane.color, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(pane.title).font(.system(size: 22, weight: .bold))
                Text(pane.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 4)
    }
}

struct SettingsCardBackground: View {
    var isHighlighted = false

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.primary.opacity(isHighlighted ? 0.06 : 0.03))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isHighlighted ? Color.accentColor : Color.primary.opacity(0.08),
                                  lineWidth: isHighlighted ? 2 : 1)
            )
    }
}

/// A form row label with a small colour badge.
struct BadgeLabel: View {
    let title: String
    var subtitle: String?
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(systemImage: systemImage, color: color, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// A slider with its value shown alongside.
struct ValueSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    let format: (Double) -> String

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: $value, in: range, step: step)
                .controlSize(.small)
                .frame(width: 180)
            Text(format(value))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

/// A miniature island for appearance previews: notch-style ears and rounded bottom corners.
struct MiniIsland: View {
    var width: CGFloat = 70
    var height: CGFloat = 22
    var cornerRadius: CGFloat = 8
    var outline: IslandOutline = .none
    var accent: Color = .orange

    var body: some View {
        let shape = NotchShape(topRadius: 3, bottomRadius: cornerRadius)
        shape
            .fill(.black)
            .overlay {
                switch outline {
                case .none: EmptyView()
                case .border: shape.stroke(.white.opacity(0.5), lineWidth: 1)
                case .glow: shape.stroke(accent.opacity(0.8), lineWidth: 1).shadow(color: accent, radius: 4)
                }
            }
            .frame(width: width + 6, height: height)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}
