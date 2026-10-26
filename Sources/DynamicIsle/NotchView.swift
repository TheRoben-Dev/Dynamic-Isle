import SwiftUI

struct NotchView: View {
    @ObservedObject var model: NotchViewModel
    let nowPlaying: NowPlayingModel
    let shelf: ShelfModel

    // Opening overshoots slightly for a lively feel; closing is quicker and settles without bounce.
    private static let openAnimation = Animation.spring(response: 0.42, dampingFraction: 0.72)
    private static let closeAnimation = Animation.spring(response: 0.3, dampingFraction: 0.95)
    private static let peekAnimation = Animation.spring(response: 0.25, dampingFraction: 0.6)

    private var topRadius: CGFloat {
        model.isExpanded ? 14 : 6
    }

    private var bottomRadius: CGFloat {
        if model.isExpanded { return 30 }
        return model.hasNotch ? 10 : model.currentSize.height / 2
    }

    var body: some View {
        let size = model.currentSize
        let shape = NotchShape(topRadius: topRadius, bottomRadius: bottomRadius)

        ZStack(alignment: .top) {
            if model.isExpanded {
                ExpandedContent(nowPlaying: nowPlaying, shelf: shelf, isDropTargeted: model.isDropTargeted)
                    .padding(.top, model.hasNotch ? model.collapsedSize.height + 4 : 14)
                    .padding(.horizontal, topRadius)
                    // Laid out at the final size so text never reflows while the island grows.
                    .frame(width: model.expandedSize.width + topRadius * 2,
                           height: model.expandedSize.height, alignment: .top)
                    .transition(.asymmetric(
                        insertion: .blurFade.animation(.spring(response: 0.38, dampingFraction: 0.85).delay(0.06)),
                        removal: .opacity.animation(.easeOut(duration: 0.1))
                    ))
            } else if model.showsLiveActivity {
                NowPlayingWings(model: nowPlaying,
                                wingWidth: model.liveActivityWingWidth,
                                notchWidth: model.collapsedSize.width,
                                height: model.collapsedSize.height)
                    .padding(.horizontal, topRadius)
                    .transition(.blurFade.animation(Self.peekAnimation))
            }
        }
        // The ears sit outside the body, so the shape is wider than the island itself.
        .frame(width: size.width + topRadius * 2, height: size.height, alignment: .top)
        .background(shape.fill(.black))
        .clipShape(shape)
        .shadow(color: .black.opacity(model.isExpanded ? 0.45 : 0), radius: 14, y: 6)
        .dropDestination(for: URL.self) { urls, _ in
            shelf.add(urls)
            return true
        } isTargeted: { targeted in
            model.isDropTargeted = targeted
            // Open right away so the shelf is there to drop onto.
            if targeted && !model.isExpanded {
                model.isPeeking = false
                model.isExpanded = true
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(model.isExpanded ? Self.openAnimation : Self.closeAnimation, value: model.isExpanded)
        .animation(Self.peekAnimation, value: model.isPeeking)
        .animation(Self.peekAnimation, value: model.showsLiveActivity)
    }
}

/// Content fades in from a soft blur while scaling down from the notch.
private struct BlurFade: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? 10 : 0)
            .opacity(active ? 0 : 1)
            .scaleEffect(active ? 0.85 : 1, anchor: .top)
    }
}

private extension AnyTransition {
    static var blurFade: AnyTransition {
        .modifier(active: BlurFade(active: true), identity: BlurFade(active: false))
    }
}

private struct ExpandedContent: View {
    let nowPlaying: NowPlayingModel
    let shelf: ShelfModel
    let isDropTargeted: Bool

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

            HStack(spacing: 10) {
                NowPlayingCard(model: nowPlaying)
                ShelfView(model: shelf, isDropTargeted: isDropTargeted)
                    .frame(width: 250)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }
}
