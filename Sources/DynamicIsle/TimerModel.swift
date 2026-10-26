import Foundation

/// A single countdown timer. A running timer's end date is persisted so it survives relaunch.
@MainActor
final class TimerModel: ObservableObject {
    enum State: Equatable {
        case idle
        case running(endDate: Date)
        case paused(remaining: TimeInterval)
    }

    static let presetMinutes = [1, 5, 10, 25]

    @Published private(set) var state = State.idle
    /// Length of the current timer, for the progress ring.
    @Published private(set) var duration: TimeInterval = 0
    /// The custom stepper's value.
    @Published var customMinutes = 15

    /// Called when a running timer reaches zero.
    var onFinish: (() -> Void)?

    private enum Key {
        static let endDate = "timerEndDate"
        static let pausedRemaining = "timerPausedRemaining"
        static let duration = "timerDuration"
    }

    private let defaults: UserDefaults
    private var finishTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        duration = defaults.double(forKey: Key.duration)
        if let endDate = defaults.object(forKey: Key.endDate) as? Date {
            state = .running(endDate: endDate)
        } else if defaults.object(forKey: Key.pausedRemaining) != nil {
            state = .paused(remaining: defaults.double(forKey: Key.pausedRemaining))
        }
    }

    var isActive: Bool { state != .idle }
    var isRunning: Bool { if case .running = state { true } else { false } }

    func remaining(at date: Date) -> TimeInterval {
        switch state {
        case .idle: 0
        case .running(let endDate): max(0, endDate.timeIntervalSince(date))
        case .paused(let remaining): remaining
        }
    }

    /// Schedules the finish callback for a timer restored at launch (fires right away if it ended while we were gone).
    func resume() {
        switch state {
        case .running(let endDate): scheduleFinish(at: endDate)
        case .paused(let remaining): start(seconds: remaining, keepingDuration: true)
        case .idle: break
        }
    }

    func start(minutes: Int) {
        start(seconds: TimeInterval(minutes * 60))
    }

    func start(seconds: TimeInterval, keepingDuration: Bool = false) {
        if !keepingDuration { duration = seconds }
        let endDate = Date.now.addingTimeInterval(seconds)
        state = .running(endDate: endDate)
        save()
        scheduleFinish(at: endDate)
    }

    func pause() {
        guard case .running(let endDate) = state else { return }
        finishTask?.cancel()
        state = .paused(remaining: max(0, endDate.timeIntervalSinceNow))
        save()
    }

    func cancel() {
        finishTask?.cancel()
        state = .idle
        duration = 0
        save()
    }

    // MARK: - Private

    private func scheduleFinish(at endDate: Date) {
        finishTask?.cancel()
        finishTask = Task { [weak self] in
            let delay = max(0, endDate.timeIntervalSinceNow)
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.state = .idle
            self.duration = 0
            self.save()
            self.onFinish?()
        }
    }

    private func save() {
        defaults.removeObject(forKey: Key.endDate)
        defaults.removeObject(forKey: Key.pausedRemaining)
        switch state {
        case .idle: break
        case .running(let endDate): defaults.set(endDate, forKey: Key.endDate)
        case .paused(let remaining): defaults.set(remaining, forKey: Key.pausedRemaining)
        }
        defaults.set(duration, forKey: Key.duration)
    }

    nonisolated static func format(_ time: TimeInterval) -> String {
        let seconds = Int(time.rounded(.up))
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
