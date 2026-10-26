import AppKit
import EventKit
import SwiftUI

struct UpcomingEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
    /// A Zoom, Google Meet or Teams link found in the event's URL, location or notes.
    let joinURL: URL?
}

struct CalendarInfo: Identifiable {
    let id: String
    let title: String
    let color: Color
}

enum CalendarAlert {
    case startingSoon
    case starting
}

/// Today's remaining events via EventKit. Access is requested lazily, the first time the calendar page is shown.
@MainActor
final class CalendarModel: ObservableObject {
    enum Access { case unknown, granted, denied }

    @Published private(set) var access: Access
    @Published private(set) var events: [UpcomingEvent] = []
    /// Every event calendar, for the settings window.
    @Published private(set) var calendars: [CalendarInfo] = []

    /// Calendars left out of "Up next" and alerts.
    var excludedCalendarIDs: Set<String> = [] {
        didSet { if oldValue != excludedCalendarIDs { refreshIfWatching() } }
    }
    /// How long before an event the heads-up alert appears.
    var leadTime: TimeInterval = 5 * 60 {
        didSet { if oldValue != leadTime { refreshIfWatching() } }
    }

    /// Called 5 minutes before an event and again when it starts.
    var onAlert: ((UpcomingEvent, CalendarAlert) -> Void)?

    private let store = EKEventStore()
    private var storeObserver: NSObjectProtocol?
    private var minuteTimer: Timer?
    private var alertTask: Task<Void, Never>?
    /// "<event id>|<alert>" pairs already shown, so a refresh never repeats an alert.
    private var announced: Set<String> = []
    private var fakeEvents: [UpcomingEvent]?

    private static let joinPattern = try! NSRegularExpression(
        pattern: #"https://[\w.-]*(zoom\.us/j/|meet\.google\.com/|teams\.microsoft\.com/l/meetup-join/|teams\.live\.com/meet/)[^\s<>"]*"#,
        options: .caseInsensitive)

    init() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .unknown
        default: access = .denied
        }
        // Without access there's nothing to watch yet; requestAccessIfNeeded() starts it later.
        if access == .granted { startWatching() }
    }

    func requestAccessIfNeeded() {
        guard access == .unknown, fakeEvents == nil else { return }
        Task {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .granted : .denied
            if granted { startWatching() }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func join(_ event: UpcomingEvent) {
        if let url = event.joinURL { NSWorkspace.shared.open(url) }
    }

    /// Debugging aid: replaces the calendar with made-up events, the first starting a few minutes from now.
    func useFakeEvents() {
        let now = Date.now
        let start = now.addingTimeInterval(leadTime - 10)
        fakeEvents = [
            UpcomingEvent(id: "fake-1", title: "Design review", start: start, end: start.addingTimeInterval(1800),
                          isAllDay: false, color: .purple, joinURL: URL(string: "https://meet.google.com/abc-defg-hij")),
            UpcomingEvent(id: "fake-2", title: "1:1 with Sam", start: now.addingTimeInterval(3 * 3600),
                          end: now.addingTimeInterval(3.5 * 3600), isAllDay: false, color: .orange, joinURL: nil),
            UpcomingEvent(id: "fake-3", title: "Gym", start: now.addingTimeInterval(5 * 3600),
                          end: now.addingTimeInterval(6 * 3600), isAllDay: false, color: .green, joinURL: nil),
        ]
        access = .granted
        startWatching()
        refresh()
    }

    // MARK: - Refresh

    private func startWatching() {
        guard minuteTimer == nil else { return }
        storeObserver = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store,
                                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // Drops finished events and rolls over at midnight; alerts are scheduled precisely below.
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
        refresh()
    }

    private func refreshIfWatching() {
        if minuteTimer != nil { refresh() }
    }

    private func refresh() {
        let now = Date.now
        if let fakeEvents {
            events = fakeEvents.filter { $0.end > now }
        } else {
            let allCalendars = store.calendars(for: .event)
            calendars = allCalendars
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                .map { CalendarInfo(id: $0.calendarIdentifier, title: $0.title, color: Color(nsColor: $0.color)) }
            let included = allCalendars.filter { !excludedCalendarIDs.contains($0.calendarIdentifier) }
            let endOfDay = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600)
            // An empty list would mean "all calendars" to EventKit.
            let predicate = store.predicateForEvents(withStart: now, end: endOfDay,
                                                     calendars: included.isEmpty ? [] : included)
            events = included.isEmpty ? [] : store.events(matching: predicate)
                .filter { $0.status != .canceled }
                .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
                .map(Self.makeEvent)
        }
        scheduleNextAlert()
    }

    private func scheduleNextAlert() {
        alertTask?.cancel()
        let now = Date.now
        let candidates = events
            .filter { !$0.isAllDay }
            .flatMap { event in
                [(event, CalendarAlert.startingSoon, event.start.addingTimeInterval(-leadTime)),
                 (event, CalendarAlert.starting, event.start)]
            }
            .filter { event, alert, fireDate in
                // A "soon" alert still makes sense if we launched inside the 5-minute window.
                !announced.contains(Self.key(event, alert)) && event.start > now.addingTimeInterval(-60)
                    && (fireDate > now.addingTimeInterval(-60) || alert == .startingSoon && event.start > now)
            }
            .sorted { $0.2 < $1.2 }
        guard let (event, alert, fireDate) = candidates.first else { return }

        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, fireDate.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self else { return }
            self.announced.insert(Self.key(event, alert))
            self.onAlert?(event, alert)
            self.scheduleNextAlert()
        }
    }

    private static func key(_ event: UpcomingEvent, _ alert: CalendarAlert) -> String {
        "\(event.id)|\(alert)"
    }

    private static func makeEvent(_ event: EKEvent) -> UpcomingEvent {
        let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        let range = NSRange(text.startIndex..., in: text)
        let joinURL = joinPattern.firstMatch(in: text, range: range)
            .flatMap { Range($0.range, in: text) }
            .flatMap { URL(string: String(text[$0])) }
        return UpcomingEvent(
            id: (event.calendarItemIdentifier) + "@\(event.startDate.timeIntervalSince1970)",
            title: event.title ?? "Untitled",
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            color: Color(nsColor: event.calendar?.color ?? .systemBlue),
            joinURL: joinURL
        )
    }
}
