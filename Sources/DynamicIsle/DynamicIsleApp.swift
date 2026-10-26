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
    private let widgets = IslandModels()
    private lazy var model = NotchViewModel(settings: widgets.settings)
    private var cancellables: Set<AnyCancellable> = []
    private var windowController: NotchWindowController?
    private lazy var settingsWindow = SettingsWindowController(widgets: widgets)
    private var statusItem: NSStatusItem?

    private var signalSources: [DispatchSourceSignal] = []

    func applicationWillTerminate(_ notification: Notification) {
        // Stops the MediaRemote adapter's perl process along with us.
        widgets.nowPlaying.setEnabled(false)
    }

    /// `kill`/`pkill` send SIGTERM, which would end the app without applicationWillTerminate
    /// and orphan the adapter process, so route it through a normal quit.
    private func handleTerminationSignals() {
        for signalNumber in [SIGTERM, SIGINT] {
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        handleTerminationSignals()
        setUpStatusItem()
        setUpMainMenu()
        model.openSettings = { [weak self] in self?.showSettings() }
        let controller = NotchWindowController(model: model, widgets: widgets)
        controller.show()
        windowController = controller

        let (settings, nowPlaying, battery, calendar, timer, activities) =
            (widgets.settings, widgets.nowPlaying, widgets.battery, widgets.calendar, widgets.timer, widgets.activities)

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
        applySettings()

        battery.onAlert = { [battery, activities, settings] alert in
            guard settings.shows(alert) else { return }
            activities.post(.battery(alert, level: battery.level))
        }
        calendar.onAlert = { [activities, settings] event, alert in
            guard settings.calendarEnabled else { return }
            activities.post(.calendar(event, alert))
        }
        timer.onFinish = { [activities, settings] in
            settings.playTimerSound()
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
        // `-debugOpenSettings widgets` opens the settings window on that pane.
        if let pane = UserDefaults.standard.string(forKey: "debugOpenSettings").flatMap(SettingsPane.init(rawValue:)) {
            settingsWindow.show(pane: pane)
        }
    }

    @objc private func showSettings() {
        settingsWindow.show()
    }

    /// Pushes settings into the widget models now and whenever they change.
    private func applySettings() {
        let (settings, nowPlaying, calendar, timer) = (widgets.settings, widgets.nowPlaying, widgets.calendar, widgets.timer)

        settings.$nowPlayingEnabled
            .sink { nowPlaying.setEnabled($0) }
            .store(in: &cancellables)
        settings.$nowPlayingShowsWings
            .sink { nowPlaying.showsWings = $0 }
            .store(in: &cancellables)
        settings.$nowPlayingHideDelay
            .sink { nowPlaying.pauseLinger = $0 }
            .store(in: &cancellables)
        settings.$excludedCalendarIDs
            .sink { calendar.excludedCalendarIDs = $0 }
            .store(in: &cancellables)
        settings.$calendarLeadMinutes
            .sink { calendar.leadTime = TimeInterval($0 * 60) }
            .store(in: &cancellables)
        settings.$timerDefaultMinutes
            .sink { minutes in if !timer.isActive { timer.customMinutes = minutes } }
            .store(in: &cancellables)
        settings.$timersEnabled
            .sink { enabled in if !enabled { timer.cancel() } }
            .store(in: &cancellables)
        // Any setting may change what the island shows, so redraw it.
        settings.objectWillChange
            .sink { [model] in model.objectWillChange.send() }
            .store(in: &cancellables)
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
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Dynamic Isle",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    /// The app has no visible menu bar (it's an agent), but key equivalents still route through the main menu,
    /// so ⌘, ⌘W and ⌘Q work while the settings window is in front.
    private func setUpMainMenu() {
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit Dynamic Isle", action: #selector(NSApplication.terminate(_:)),
                                   keyEquivalent: "q"))

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))

        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))

        let mainMenu = NSMenu()
        for submenu in [appMenu, editMenu, windowMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        NSApp.mainMenu = mainMenu
    }
}
