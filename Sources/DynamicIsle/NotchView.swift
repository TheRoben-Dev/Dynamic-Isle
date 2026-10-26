import SwiftUI

struct NotchView: View {
    @ObservedObject var model: NotchViewModel

    private var cornerRadius: CGFloat {
        if model.isExpanded { return 28 }
        return model.hasNotch ? 10 : model.collapsedSize.height / 2
    }

    var body: some View {
        let size = model.currentSize
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: cornerRadius,
                                           bottomTrailingRadius: cornerRadius,
                                           style: .continuous)

        ZStack(alignment: .top) {
            shape.fill(.black)

            if model.isExpanded {
                // Laid out at the final size so text never reflows while the island grows;
                // the shape mask reveals it as the island opens.
                ExpandedContent()
                    .padding(.top, model.hasNotch ? model.collapsedSize.height + 4 : 14)
                    .frame(width: model.expandedSize.width, height: model.expandedSize.height, alignment: .top)
                    .transition(.contentReveal)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .background(
            shape
                .fill(.black)
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                .opacity(model.isExpanded ? 1 : 0)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

extension NotchView {
    /// Opening: a soft spring with a hint of overshoot, like the system Dynamic Island.
    static let openAnimation = Animation.spring(response: 0.42, dampingFraction: 0.74)
    /// Closing: quicker and critically damped so it snaps back into the notch without wobble.
    static let closeAnimation = Animation.spring(response: 0.3, dampingFraction: 1)
}

private struct BlurScaleModifier: ViewModifier {
    let progress: CGFloat  // 0 = hidden, 1 = shown

    func body(content: Content) -> some View {
        content
            .blur(radius: (1 - progress) * 8)
            .scaleEffect(0.92 + 0.08 * progress, anchor: .top)
            .opacity(progress)
    }
}

private extension AnyTransition {
    /// Content fades in slightly after the island starts growing and leaves quickly on close.
    static var contentReveal: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurScaleModifier(progress: 0), identity: BlurScaleModifier(progress: 1))
                .animation(.smooth(duration: 0.32).delay(0.07)),
            removal: .modifier(active: BlurScaleModifier(progress: 0), identity: BlurScaleModifier(progress: 1))
                .animation(.easeIn(duration: 0.12))
        )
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
