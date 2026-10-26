import AppKit
import SwiftUI

/// Expanded island size presets.
enum IslandSize: String, CaseIterable, Identifiable {
    case compact, regular, large
    var id: Self { self }

    var title: String { rawValue.capitalized }

    var expandedSize: CGSize {
        switch self {
        // The header shares the notch band, so the cards start right below the notch.
        case .compact: CGSize(width: 600, height: 148)
        case .regular: CGSize(width: 660, height: 162)
        case .large: CGSize(width: 740, height: 186)
        }
    }

    var shelfWidth: CGFloat {
        switch self {
        case .compact: 220
        case .regular: 250
        case .large: 290
        }
    }

    var maxCalendarEvents: Int { self == .compact ? 2 : 3 }
}

/// Spring presets for the island's open, close and peek animations.
enum AnimationStyle: String, CaseIterable, Identifiable {
    case snappy, smooth, bouncy
    var id: Self { self }

    var title: String { rawValue.capitalized }

    var open: Animation {
        switch self {
        case .snappy: .spring(response: 0.3, dampingFraction: 0.85)
        case .smooth: .spring(response: 0.42, dampingFraction: 0.72)
        case .bouncy: .spring(response: 0.5, dampingFraction: 0.6)
        }
    }

    var close: Animation {
        switch self {
        case .snappy: .spring(response: 0.22, dampingFraction: 1)
        case .smooth: .spring(response: 0.3, dampingFraction: 0.95)
        case .bouncy: .spring(response: 0.35, dampingFraction: 0.8)
        }
    }

    var peek: Animation {
        switch self {
        case .snappy: .spring(response: 0.2, dampingFraction: 0.75)
        case .smooth: .spring(response: 0.25, dampingFraction: 0.6)
        case .bouncy: .spring(response: 0.3, dampingFraction: 0.5)
        }
    }
}

enum AccentMode: String, CaseIterable, Identifiable {
    /// Taken from the current artwork.
    case automatic
    case fixed
    var id: Self { self }
}

enum IslandOutline: String, CaseIterable, Identifiable {
    case none, border, glow
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

/// Which screen hosts the island.
enum DisplayChoice: Hashable {
    /// The built-in notched display if there is one, otherwise the main display.
    case automatic
    case main
    case named(String)

    init(storageValue: String) {
        switch storageValue {
        case "main": self = .main
        case let value where value.hasPrefix("screen:"): self = .named(String(value.dropFirst("screen:".count)))
        default: self = .automatic
        }
    }

    var storageValue: String {
        switch self {
        case .automatic: "automatic"
        case .main: "main"
        case .named(let name): "screen:" + name
        }
    }
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, widgets, appearance, behavior, about
    var id: Self { self }
}

/// Every user setting, backed by UserDefaults. Models and views observe it, so changes apply immediately.
@MainActor
final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults

    // MARK: General
    @Published var displayChoice: DisplayChoice { didSet { save(displayChoice.storageValue, "displayChoice") } }
    @Published var showOnNonNotchedDisplays: Bool { didSet { save(showOnNonNotchedDisplays, "showOnNonNotchedDisplays") } }

    // MARK: Widgets
    @Published var nowPlayingEnabled: Bool { didSet { save(nowPlayingEnabled, "nowPlayingEnabled") } }
    @Published var shelfEnabled: Bool { didSet { save(shelfEnabled, "shelfEnabled") } }
    @Published var batteryEnabled: Bool { didSet { save(batteryEnabled, "batteryEnabled") } }
    @Published var calendarEnabled: Bool { didSet { save(calendarEnabled, "calendarEnabled") } }
    @Published var timersEnabled: Bool { didSet { save(timersEnabled, "timersEnabled") } }
    @Published var pageOrder: [ExpandedTab] { didSet { save(pageOrder.map(\.rawValue), "pageOrder") } }

    @Published var nowPlayingShowsWings: Bool { didSet { save(nowPlayingShowsWings, "nowPlayingShowsWings") } }
    /// Seconds the wings stay after pausing.
    @Published var nowPlayingHideDelay: Double { didSet { save(nowPlayingHideDelay, "nowPlayingHideDelay") } }
    @Published var shelfRemovesAfterDragOut: Bool { didSet { save(shelfRemovesAfterDragOut, "shelfRemovesAfterDragOut") } }
    @Published var batteryAlertsPluggedIn: Bool { didSet { save(batteryAlertsPluggedIn, "batteryAlertsPluggedIn") } }
    @Published var batteryAlertsUnplugged: Bool { didSet { save(batteryAlertsUnplugged, "batteryAlertsUnplugged") } }
    @Published var batteryAlertsLow: Bool { didSet { save(batteryAlertsLow, "batteryAlertsLow") } }
    @Published var batteryAlertsFull: Bool { didSet { save(batteryAlertsFull, "batteryAlertsFull") } }
    /// Excluded rather than included, so newly added calendars show up by default.
    @Published var excludedCalendarIDs: Set<String> { didSet { save(Array(excludedCalendarIDs), "excludedCalendarIDs") } }
    @Published var calendarLeadMinutes: Int { didSet { save(calendarLeadMinutes, "calendarLeadMinutes") } }
    @Published var timerDefaultMinutes: Int { didSet { save(timerDefaultMinutes, "timerDefaultMinutes") } }
    /// A system sound name, or "" for none.
    @Published var timerSound: String { didSet { save(timerSound, "timerSound") } }

    // MARK: Appearance
    @Published var islandSize: IslandSize { didSet { save(islandSize.rawValue, "islandSize") } }
    @Published var cornerRadius: Double { didSet { save(cornerRadius, "cornerRadius") } }
    @Published var accentMode: AccentMode { didSet { save(accentMode.rawValue, "accentMode") } }
    @Published var fixedAccent: Color { didSet { save(Self.components(of: fixedAccent), "fixedAccent") } }
    @Published var outline: IslandOutline { didSet { save(outline.rawValue, "outline") } }
    @Published var animationStyle: AnimationStyle { didSet { save(animationStyle.rawValue, "animationStyle") } }

    // MARK: Behavior
    @Published var openDelayMilliseconds: Double { didSet { save(openDelayMilliseconds, "openDelayMilliseconds") } }
    @Published var closeDelayMilliseconds: Double { didSet { save(closeDelayMilliseconds, "closeDelayMilliseconds") } }
    @Published var openOnClick: Bool { didSet { save(openOnClick, "openOnClick") } }
    @Published var hapticOnOpen: Bool { didSet { save(hapticOnOpen, "hapticOnOpen") } }
    @Published var hideInFullScreen: Bool { didSet { save(hideInFullScreen, "hideInFullScreen") } }

    /// The pane the settings window shows; not persisted.
    @Published var selectedPane = SettingsPane.general

    static let calendarLeadChoices = [1, 5, 10, 15]
    static let hideDelayChoices: [Double] = [2, 5, 10, 30]

    /// Built-in alert sounds, for the timer's finish sound.
    static let systemSounds: [String] = {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return files.map { ($0 as NSString).deletingPathExtension }.sorted()
    }()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func value<T>(_ key: String, _ fallback: T) -> T { defaults.object(forKey: key) as? T ?? fallback }

        displayChoice = DisplayChoice(storageValue: value("displayChoice", "automatic"))
        showOnNonNotchedDisplays = value("showOnNonNotchedDisplays", true)

        nowPlayingEnabled = value("nowPlayingEnabled", true)
        shelfEnabled = value("shelfEnabled", true)
        batteryEnabled = value("batteryEnabled", true)
        calendarEnabled = value("calendarEnabled", true)
        timersEnabled = value("timersEnabled", true)
        let storedOrder = value("pageOrder", [String]()).compactMap(ExpandedTab.init(rawValue:))
        // Keep the user's order and append any page added since.
        pageOrder = storedOrder + ExpandedTab.allCases.filter { !storedOrder.contains($0) }

        nowPlayingShowsWings = value("nowPlayingShowsWings", true)
        nowPlayingHideDelay = value("nowPlayingHideDelay", 5)
        shelfRemovesAfterDragOut = value("shelfRemovesAfterDragOut", false)
        batteryAlertsPluggedIn = value("batteryAlertsPluggedIn", true)
        batteryAlertsUnplugged = value("batteryAlertsUnplugged", true)
        batteryAlertsLow = value("batteryAlertsLow", true)
        batteryAlertsFull = value("batteryAlertsFull", true)
        excludedCalendarIDs = Set(value("excludedCalendarIDs", [String]()))
        calendarLeadMinutes = value("calendarLeadMinutes", 5)
        timerDefaultMinutes = value("timerDefaultMinutes", 15)
        timerSound = value("timerSound", "Glass")

        islandSize = IslandSize(rawValue: value("islandSize", "")) ?? .regular
        cornerRadius = value("cornerRadius", 30)
        accentMode = AccentMode(rawValue: value("accentMode", "")) ?? .automatic
        fixedAccent = Self.color(from: value("fixedAccent", [Double]())) ?? .orange
        outline = IslandOutline(rawValue: value("outline", "")) ?? .none
        animationStyle = AnimationStyle(rawValue: value("animationStyle", "")) ?? .smooth

        openDelayMilliseconds = value("openDelayMilliseconds", 80)
        closeDelayMilliseconds = value("closeDelayMilliseconds", 250)
        openOnClick = value("openOnClick", false)
        hapticOnOpen = value("hapticOnOpen", false)
        hideInFullScreen = value("hideInFullScreen", true)
    }

    /// Pages whose widgets are enabled, in the user's order.
    var visiblePages: [ExpandedTab] {
        pageOrder.filter { page in
            switch page {
            case .home: nowPlayingEnabled || shelfEnabled
            case .calendar: calendarEnabled
            case .timer: timersEnabled
            }
        }
    }

    func shows(_ alert: BatteryAlert) -> Bool {
        guard batteryEnabled else { return false }
        return switch alert {
        case .pluggedIn: batteryAlertsPluggedIn
        case .unplugged: batteryAlertsUnplugged
        case .low: batteryAlertsLow
        case .fullyCharged: batteryAlertsFull
        }
    }

    func accent(artwork: Color) -> Color {
        accentMode == .automatic ? artwork : fixedAccent
    }

    func playTimerSound() {
        guard !timerSound.isEmpty else { return }
        NSSound(named: timerSound)?.play()
    }

    // MARK: - Storage

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }

    private static func components(of color: Color) -> [Double] {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return [] }
        return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent].map(Double.init)
    }

    private static func color(from components: [Double]) -> Color? {
        guard components.count == 4 else { return nil }
        return Color(.sRGB, red: components[0], green: components[1], blue: components[2], opacity: components[3])
    }
}
