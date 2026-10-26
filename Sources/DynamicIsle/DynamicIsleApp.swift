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
    private let widgets = IslandModels()
    private var cancellables: Set<AnyCancellable> = []
    private var windowController: NotchWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpStatusItem()
        let controller = NotchWindowController(model: model, widgets: widgets)
        controller.show()
        windowController = controller

        let (nowPlaying, battery, calendar, timer, activities) =
            (widgets.nowPlaying, widgets.battery, widgets.calendar, widgets.timer, widgets.activities)

        // Wings show for Now Playing, a timer, and any transient activity.
        nowPlaying.$isLiveActivityActive
            .combineLatest(timer.$state.map { $0 != .idle }, activities.$current.map { $0 != nil })
            .map { $0 || $1 || $2 }
            .removeDuplicates()
            .sink { [model] active in model.showsLiveActivity = active }
            .store(in: &cancellables)
        activities.$current
            .sink { [model] activity in
                model.activityWingWidth = activity?.wingWidth
                model.isActivityProminent = activity?.isProminent ?? false
            }
            .store(in: &cancellables)
        Task { await nowPlaying.start() }

        battery.onAlert = { [battery, activities] alert in
            activities.post(.battery(alert, level: battery.level))
        }
        calendar.onAlert = { [activities] event, alert in
            activities.post(.calendar(event, alert))
        }
        timer.onFinish = { [activities] in
            NSSound(named: "Glass")?.play()
            activities.post(.timerFinished())
        }
        timer.resume()

        postDebugBatteryAlertIfRequested()
        // Debugging aids for screenshots: `-debugCalendarEvent YES` fakes events (one starting in 5 minutes),
        // `-debugTimer 10` starts a 10 second timer.
        if UserDefaults.standard.bool(forKey: "debugCalendarEvent") {
            calendar.useFakeEvents()
        }
        let debugTimerSeconds = UserDefaults.standard.double(forKey: "debugTimer")
        if debugTimerSeconds > 0 {
            timer.start(seconds: debugTimerSeconds)
        }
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
        Task { [activities = widgets.activities, battery = widgets.battery] in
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
