import SwiftUI

struct NotchView: View {
    @ObservedObject var model: NotchViewModel
    @ObservedObject var settings: SettingsStore
    let widgets: IslandModels
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var topRadius: CGFloat {
        model.isExpanded ? 14 : 6
    }

    private var bottomRadius: CGFloat {
        if model.isExpanded { return settings.cornerRadius }
        return model.hasNotch ? 10 : model.currentSize.height / 2
    }

    var body: some View {
        let size = model.currentSize
        let shape = NotchShape(topRadius: topRadius, bottomRadius: bottomRadius)
        // Reduce Motion swaps every spring for a short fade-like ease.
        let animations = reduceMotion ? IslandAnimations.reduced : IslandAnimations(settings.animationStyle)

        ZStack(alignment: .top) {
            if model.isExpanded {
                ExpandedContent(model: model, settings: settings, widgets: widgets)
                    .padding(.top, model.hasNotch ? 0 : 10)
                    .padding(.horizontal, topRadius)
                    // Laid out at the final size so text never reflows while the island grows.
                    .frame(width: model.expandedSize.width + topRadius * 2,
                           height: model.expandedSize.height, alignment: .top)
                    .transition(.asymmetric(
                        insertion: .blurFade.animation(.spring(response: 0.38, dampingFraction: 0.85).delay(0.06)),
                        removal: .opacity.animation(.easeOut(duration: 0.1))
                    ))
            } else if model.showsLiveActivity {
                CollapsedWings(model: model, settings: settings, activities: widgets.activities,
                               timer: widgets.timer, nowPlaying: widgets.nowPlaying)
                    .padding(.horizontal, topRadius)
                    .transition(.blurFade.animation(animations.peek))
            }
        }
        // The ears sit outside the body, so the shape is wider than the island itself.
        .frame(width: size.width + topRadius * 2, height: size.height, alignment: .top)
        .background(shape.fill(.black))
        .clipShape(shape)
        .overlay(outline(shape))
        .dropDestination(for: URL.self) { urls, _ in
            guard settings.shelfEnabled else { return false }
            widgets.shelf.add(urls)
            return true
        } isTargeted: { targeted in
            guard settings.shelfEnabled else { return }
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
        .opacity(model.isHiddenForFullScreen ? 0 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(model.isExpanded ? animations.open : animations.close, value: model.isExpanded)
        .animation(animations.peek, value: model.isPeeking)
        .animation(animations.peek, value: model.showsLiveActivity)
        .animation(animations.peek, value: model.activityWingWidth)
        .animation(animations.peek, value: model.isActivityProminent)
        .animation(animations.open, value: settings.islandSize)
        .animation(.easeOut(duration: 0.2), value: model.isHiddenForFullScreen)
    }

    @ViewBuilder
    private func outline(_ shape: NotchShape) -> some View {
        switch settings.outline {
        case .none:
            EmptyView()
        case .border:
            shape.stroke(.white.opacity(0.18), lineWidth: 1)
        case .glow:
            let accent = settings.accent(artwork: widgets.nowPlaying.accentColor)
            shape.stroke(accent.opacity(0.5), lineWidth: 1)
                .shadow(color: accent.opacity(model.isExpanded ? 0.6 : 0.35), radius: model.isExpanded ? 10 : 5)
        }
    }
}

/// The springs in use, from the Animation setting or a gentle ease under Reduce Motion.
private struct IslandAnimations {
    let open: Animation
    let close: Animation
    let peek: Animation

    init(_ style: AnimationStyle) {
        open = style.open
        close = style.close
        peek = style.peek
    }

    private init(all animation: Animation) {
        open = animation
        close = animation
        peek = animation
    }

    static let reduced = IslandAnimations(all: .easeInOut(duration: 0.2))
}

/// What the collapsed island shows beside the notch. Priority, highest first:
/// 1. a transient activity (charging, calendar or timer-done alert);
/// 2. a running or paused timer, unless music is playing and more than a minute is left;
/// 3. Now Playing.
private struct CollapsedWings: View {
    @ObservedObject var model: NotchViewModel
    @ObservedObject var settings: SettingsStore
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
            } else if timer.isActive && settings.timersEnabled {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if !nowPlaying.isLiveActivityActive || timer.remaining(at: context.date) < 60 {
                        TimerWings(model: timer, wingWidth: model.liveActivityWingWidth,
                                   notchWidth: model.collapsedSize.width, height: model.collapsedSize.height)
                    } else {
                        nowPlayingWings
                    }
                }
                .transition(.blurFade)
            } else if nowPlaying.isLiveActivityActive {
                nowPlayingWings.transition(.blurFade)
            }
        }
        .animation(settings.animationStyle.peek, value: activities.current?.id)
        .animation(settings.animationStyle.peek, value: timer.isActive)
    }

    private var nowPlayingWings: some View {
        NowPlayingWings(model: nowPlaying, accent: settings.accent(artwork: nowPlaying.accentColor),
                        wingWidth: model.liveActivityWingWidth,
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
    @ObservedObject var settings: SettingsStore
    let widgets: IslandModels

    var body: some View {
        VStack(alignment: .leading, spacing: model.hasNotch ? 6 : 10) {
            header
            Group {
                switch model.visibleTab {
                case .home:
                    HStack(spacing: 10) {
                        if settings.nowPlayingEnabled {
                            NowPlayingCard(model: widgets.nowPlaying,
                                           accent: settings.accentMode == .fixed ? settings.fixedAccent : nil)
                        }
                        if settings.shelfEnabled {
                            ShelfView(model: widgets.shelf, isDropTargeted: model.isDropTargeted,
                                      removesAfterDragOut: settings.shelfRemovesAfterDragOut)
                                .frame(maxWidth: settings.nowPlayingEnabled ? settings.islandSize.shelfWidth : .infinity)
                        }
                    }
                case .calendar:
                    UpNextCard(model: widgets.calendar, maxEvents: settings.islandSize.maxCalendarEvents)
                case .timer:
                    TimerPanel(model: widgets.timer, quickStartWidth: settings.islandSize.shelfWidth)
                case nil:
                    Label("All widgets are turned off in Settings", systemImage: "square.dashed")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }

    /// On notched screens the header sits in the band beside the camera housing: page buttons and settings
    /// on the left, battery and clock on the right. Elsewhere it's an ordinary row at the top.
    private var header: some View {
        let pages = settings.visiblePages
        let notchClearance: CGFloat = 8

        return HStack(spacing: 0) {
            HStack(spacing: 4) {
                // Page buttons only make sense with more than one page.
                if pages.count > 1 {
                    TabSwitcher(pages: pages, selection: $model.selectedTab, visible: model.visibleTab,
                                timer: widgets.timer)
                }
                Button(action: model.openSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 26, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Settings…")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if model.hasNotch {
                Color.clear.frame(width: model.collapsedSize.width + notchClearance * 2)
            }

            HStack(spacing: 10) {
                if settings.batteryEnabled {
                    BatteryIndicator(model: widgets.battery)
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .monospacedDigit()
                }
                .font(.system(size: 13, weight: .medium))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: model.hasNotch ? model.collapsedSize.height : 24)
    }
}

private struct TabSwitcher: View {
    let pages: [ExpandedTab]
    @Binding var selection: ExpandedTab
    let visible: ExpandedTab?
    @ObservedObject var timer: TimerModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(pages, id: \.self) { tab in
                let isSelected = visible == tab
                Button { selection = tab } label: {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        // A running timer tints its tab so it's findable from other pages.
                        .foregroundStyle(tab == .timer && timer.isActive ? .orange
                                         : .white.opacity(isSelected ? 1 : 0.5))
                        .frame(width: 30, height: 24)
                        .background(Capsule().fill(.white.opacity(isSelected ? 0.16 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tab.title)
            }
        }
        .animation(.easeOut(duration: 0.15), value: visible)
    }
}
