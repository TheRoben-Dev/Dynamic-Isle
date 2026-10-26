import AppKit
import Combine

/// Pages of the expanded island, picked from the header.
enum ExpandedTab: String, CaseIterable {
    /// Now Playing and the file shelf.
    case home
    case calendar
    case timer

    var systemImage: String {
        switch self {
        case .home: "music.note"
        case .calendar: "calendar"
        case .timer: "timer"
        }
    }

    var title: String {
        switch self {
        case .home: "Now Playing & Shelf"
        case .calendar: "Calendar"
        case .timer: "Timer"
        }
    }
}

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
    /// The transient activity on screen is prominent (e.g. a finished timer), so the island grows a little.
    @Published var isActivityProminent = false
    /// The expanded page, remembered across launches.
    @Published var selectedTab = ExpandedTab(rawValue: UserDefaults.standard.string(forKey: "expandedTab") ?? "") ?? .home {
        didSet { UserDefaults.standard.set(selectedTab.rawValue, forKey: "expandedTab") }
    }
    /// Files are being dragged over the island.
    @Published var isDropTargeted = false
    /// Hidden while a full-screen app is in front (when that setting is on).
    @Published var isHiddenForFullScreen = false

    let settings: SettingsStore
    /// Opens the settings window; set by the app delegate.
    var openSettings: () -> Void = {}

    init(settings: SettingsStore) {
        self.settings = settings
    }

    /// Non-notched screens need a little extra height for their header row.
    var expandedSize: CGSize {
        let size = settings.islandSize.expandedSize
        return hasNotch ? size : CGSize(width: size.width, height: size.height + 8)
    }

    /// The selected page, falling back to the first enabled one when its widgets were turned off.
    var visibleTab: ExpandedTab? {
        let pages = settings.visiblePages
        return pages.contains(selectedTab) ? selectedTab : pages.first
    }
    let liveActivityWingWidth: CGFloat = 70
    private let peekGrowth = CGSize(width: 18, height: 4)
    private let prominentGrowth = CGSize(width: 24, height: 8)

    var collapsedSize: CGSize {
        geometry?.collapsedSize ?? NotchGeometry.fallbackSize
    }

    /// The collapsed island including any live activity wings; the hover hot zone follows this.
    var restingSize: CGSize {
        guard showsLiveActivity else { return collapsedSize }
        let growth = isActivityProminent ? prominentGrowth : .zero
        return CGSize(width: collapsedSize.width + wingWidth * 2 + growth.width,
                      height: collapsedSize.height + growth.height)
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
