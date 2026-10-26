import SwiftUI

struct NotchView: View {
    @ObservedObject var model: NotchViewModel

    private var cornerRadius: CGFloat {
        if model.isExpanded { return 28 }
        return model.hasNotch ? 10 : model.collapsedSize.height / 2
    }

    var body: some View {
        let size = model.currentSize

        ZStack(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: cornerRadius,
                                   bottomTrailingRadius: cornerRadius,
                                   style: .continuous)
                .fill(.black)
                .shadow(color: .black.opacity(model.isExpanded ? 0.45 : 0), radius: 14, y: 6)

            if model.isExpanded {
                ExpandedContent()
                    .padding(.top, model.hasNotch ? model.collapsedSize.height + 4 : 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: model.isExpanded)
    }
}

private struct ExpandedContent: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Dynamic Isle", systemImage: "rectangle.topthird.inset.filled")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .monospacedDigit()
                }
                .font(.system(size: 13, weight: .medium))
            }

            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white.opacity(0.08))
                .overlay(
                    Text("Widgets land here in step 2")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                )
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }
}
