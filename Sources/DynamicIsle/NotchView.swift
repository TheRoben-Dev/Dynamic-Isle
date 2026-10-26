import SwiftUI

struct NotchView: View {
    @ObservedObject var model: NotchViewModel
    let widgets: IslandModels

    // Opening overshoots slightly for a lively feel; closing is quicker and settles without bounce.
    private static let openAnimation = Animation.spring(response: 0.42, dampingFraction: 0.72)
    private static let closeAnimation = Animation.spring(response: 0.3, dampingFraction: 0.95)
    static let peekAnimation = Animation.spring(response: 0.25, dampingFraction: 0.6)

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
                ExpandedContent(model: model, widgets: widgets)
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
                CollapsedWings(model: model, widgets: widgets, activities: widgets.activities,
                               timer: widgets.timer, nowPlaying: widgets.nowPlaying)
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
            widgets.shelf.add(urls)
            return true
        } isTargeted: { targeted in
            model.isDropTargeted = targeted
            // Open right away on the shelf's page so there's something to drop onto.
            if targeted {
                model.selectedTab = .home
                if !model.isExpanded {
                    model.isPeeking = false
                    model.isExpanded = true
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(model.isExpanded ? Self.openAnimation : Self.closeAnimation, value: model.isExpanded)
        .animation(Self.peekAnimation, value: model.isPeeking)
        .animation(Self.peekAnimation, value: model.showsLiveActivity)
        .animation(Self.peekAnimation, value: model.activityWingWidth)
        .animation(Self.peekAnimation, value: model.isActivityProminent)
    }
}

/// What the collapsed island shows beside the notch. Priority, highest first:
/// 1. a transient activity (charging, calendar or timer-done alert);
/// 2. a running or paused timer, unless music is playing and more than a minute is left;
/// 3. Now Playing.
private struct CollapsedWings: View {
    @ObservedObject var model: NotchViewModel
    let widgets: IslandModels
    @ObservedObject var activities: ActivityCenter
    @ObservedObject var timer: TimerModel
    @ObservedObject var nowPlaying: NowPlayingModel

    var body: some View {
        Group {
            if let activity = activities.current {
                IslandWings(wingWidth: activity.wingWidth ?? model.liveActivityWingWidth,
                            notchWidth: model.collapsedSize.width,
                            height: model.restingSize.height) {
                    activity.leading
                } trailing: {
                    activity.trailing
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .id(activity.id)
                .transition(.blurFade)
            } else if timer.isActive {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if !nowPlaying.isLiveActivityActive || timer.remaining(at: context.date) < 60 {
                        TimerWings(model: timer, wingWidth: model.liveActivityWingWidth,
                                   notchWidth: model.collapsedSize.width, height: model.collapsedSize.height)
                    } else {
                        nowPlayingWings
                    }
                }
                .transition(.blurFade)
            } else {
                nowPlayingWings.transition(.blurFade)
            }
        }
        .animation(NotchView.peekAnimation, value: activities.current?.id)
        .animation(NotchView.peekAnimation, value: timer.isActive)
    }

    private var nowPlayingWings: some View {
        NowPlayingWings(model: nowPlaying, wingWidth: model.liveActivityWingWidth,
                        notchWidth: model.collapsedSize.width, height: model.collapsedSize.height)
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
    @ObservedObject var model: NotchViewModel
    let widgets: IslandModels

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TabSwitcher(selection: $model.selectedTab, timer: widgets.timer)
                Spacer()
                BatteryIndicator(model: widgets.battery)
                    .padding(.trailing, 6)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .monospacedDigit()
                }
                .font(.system(size: 13, weight: .medium))
            }

            Group {
                switch model.selectedTab {
                case .home:
                    HStack(spacing: 10) {
                        NowPlayingCard(model: widgets.nowPlaying)
                        ShelfView(model: widgets.shelf, isDropTargeted: model.isDropTargeted)
                            .frame(width: 250)
                    }
                case .calendar:
                    UpNextCard(model: widgets.calendar)
                case .timer:
                    TimerPanel(model: widgets.timer)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }
}

private struct TabSwitcher: View {
    @Binding var selection: ExpandedTab
    @ObservedObject var timer: TimerModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ExpandedTab.allCases, id: \.self) { tab in
                Button { selection = tab } label: {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        // A running timer tints its tab so it's findable from other pages.
                        .foregroundStyle(tab == .timer && timer.isActive ? .orange
                                         : .white.opacity(selection == tab ? 1 : 0.5))
                        .frame(width: 30, height: 22)
                        .background(Capsule().fill(.white.opacity(selection == tab ? 0.16 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tab.title)
            }
        }
        .animation(.easeOut(duration: 0.15), value: selection)
    }
}
