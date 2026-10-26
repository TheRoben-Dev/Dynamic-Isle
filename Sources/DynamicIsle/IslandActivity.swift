import SwiftUI

/// A transient alert shown in the collapsed island's wings for a few seconds (charging, timers, reminders...).
/// While one is showing it temporarily replaces any persistent live activity such as Now Playing.
struct IslandActivity: Identifiable {
    let id = UUID()
    let leading: AnyView
    let trailing: AnyView
    var duration: Duration = .seconds(3)
    /// Width of each wing; activities with longer labels can ask for more than the default.
    var wingWidth: CGFloat?
    /// Prominent activities (a finished timer) make the island a little larger and go away when hovered.
    var isProminent = false

    init<Leading: View, Trailing: View>(duration: Duration = .seconds(3),
                                        wingWidth: CGFloat? = nil,
                                        isProminent: Bool = false,
                                        @ViewBuilder leading: () -> Leading,
                                        @ViewBuilder trailing: () -> Trailing) {
        self.duration = duration
        self.wingWidth = wingWidth
        self.isProminent = isProminent
        self.leading = AnyView(leading())
        self.trailing = AnyView(trailing())
    }
}

/// Shows posted activities one at a time, each for its duration.
@MainActor
final class ActivityCenter: ObservableObject {
    @Published private(set) var current: IslandActivity?

    private var pending: [IslandActivity] = []
    private var timer: Task<Void, Never>?

    func post(_ activity: IslandActivity) {
        pending.append(activity)
        if timer == nil { showNext() }
    }

    /// Hovering the island acknowledges a prominent activity.
    func dismissProminent() {
        guard current?.isProminent == true else { return }
        timer?.cancel()
        showNext()
    }

    private func showNext() {
        guard !pending.isEmpty else {
            current = nil
            timer = nil
            return
        }
        let next = pending.removeFirst()
        current = next
        timer = Task { [weak self] in
            try? await Task.sleep(for: next.duration)
            guard !Task.isCancelled else { return }
            self?.showNext()
        }
    }
}

/// Lays out content in the two wings beside the physical notch.
struct IslandWings<Leading: View, Trailing: View>: View {
    let wingWidth: CGFloat
    let notchWidth: CGFloat
    let height: CGFloat
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(width: wingWidth)
            Color.clear.frame(width: notchWidth)
            trailing.frame(width: wingWidth)
        }
        .frame(height: height)
    }
}
