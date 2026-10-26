import AppKit
import Combine

@MainActor
final class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    /// Cursor is over the collapsed island; it grows slightly as instant feedback before opening.
    @Published var isPeeking = false
    @Published var geometry: NotchGeometry?
    /// A live activity (e.g. Now Playing) is showing, so the collapsed island grows wings beside the notch.
    @Published var showsLiveActivity = false
    /// Wing width requested by the transient activity on screen, if any.
    @Published var activityWingWidth: CGFloat?
    /// Files are being dragged over the island.
    @Published var isDropTargeted = false

    let expandedSize = CGSize(width: 660, height: 190)
    let liveActivityWingWidth: CGFloat = 70
    private let peekGrowth = CGSize(width: 18, height: 4)

    var collapsedSize: CGSize {
        geometry?.collapsedSize ?? NotchGeometry.fallbackSize
    }

    /// The collapsed island including any live activity wings; the hover hot zone follows this.
    var restingSize: CGSize {
        guard showsLiveActivity else { return collapsedSize }
        return CGSize(width: collapsedSize.width + wingWidth * 2, height: collapsedSize.height)
    }

    var wingWidth: CGFloat {
        activityWingWidth ?? liveActivityWingWidth
    }

    var currentSize: CGSize {
        if isExpanded { return expandedSize }
        if isPeeking {
            return CGSize(width: restingSize.width + peekGrowth.width,
                          height: restingSize.height + peekGrowth.height)
        }
        return restingSize
    }

    var hasNotch: Bool {
        geometry?.hasNotch ?? false
    }
}
