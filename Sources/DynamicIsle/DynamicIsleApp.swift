import AppKit
import Combine

@main
enum DynamicIsleApp {
    // NSApplication.delegate is weak, so keep the delegate alive here.
    private static var delegate: AppDelegate?

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = NotchViewModel()
    private let nowPlaying = NowPlayingModel()
    private let shelf = ShelfModel()
    private let battery = BatteryModel()
    private let activities = ActivityCenter()
    private var cancellables: Set<AnyCancellable> = []
    private var windowController: NotchWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpStatusItem()
        let controller = NotchWindowController(model: model, nowPlaying: nowPlaying, shelf: shelf,
                                               battery: battery, activities: activities)
        controller.show()
        windowController = controller

        // Wings show for Now Playing and for any transient activity.
        nowPlaying.$isLiveActivityActive
            .combineLatest(activities.$current.map { $0 != nil })
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [model] active in model.showsLiveActivity = active }
            .store(in: &cancellables)
        activities.$current
            .map { $0?.wingWidth }
            .removeDuplicates()
            .sink { [model] width in model.activityWingWidth = width }
            .store(in: &cancellables)
        Task { await nowPlaying.start() }

        battery.onAlert = { [battery, activities] alert in
            activities.post(.battery(alert, level: battery.level))
        }
        postDebugBatteryAlertIfRequested()
    }

    /// Debugging aid for screenshots: `open DynamicIsle.app --args -debugBatteryAlert pluggedIn`
    /// (also `unplugged`, `low20`, `low10`, `full`, or `all` to queue every alert).
    private func postDebugBatteryAlertIfRequested() {
        guard let name = UserDefaults.standard.string(forKey: "debugBatteryAlert") else { return }
        let alerts: [String: BatteryAlert] = [
            "pluggedIn": .pluggedIn, "unplugged": .unplugged,
            "low20": .low(threshold: 20), "low10": .low(threshold: 10), "full": .fullyCharged,
        ]
        let levels: [String: Double] = ["low20": 0.2, "low10": 0.1, "full": 1]
        let names = name == "all" ? ["pluggedIn", "unplugged", "low20", "low10", "full"] : [name]
        Task { [activities, battery] in
            try? await Task.sleep(for: .seconds(1))
            for name in names {
                guard let alert = alerts[name] else { continue }
                activities.post(.battery(alert, level: levels[name] ?? battery.level))
            }
        }
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                     accessibilityDescription: "Dynamic Isle")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Quit Dynamic Isle",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }
}
