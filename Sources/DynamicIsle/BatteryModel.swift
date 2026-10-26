import Foundation
import IOKit.ps

enum BatteryAlert: Equatable {
    case pluggedIn
    case unplugged
    case low(threshold: Int)
    case fullyCharged
}

/// Internal battery state from IOKit power sources, updated by change notifications rather than polling.
@MainActor
final class BatteryModel: ObservableObject {
    /// Charge in percent, or nil on Macs without a battery.
    @Published private(set) var percentage: Int?
    @Published private(set) var isCharging = false
    @Published private(set) var isPluggedIn = false
    /// Minutes until full or empty, when macOS has an estimate.
    @Published private(set) var minutesToFull: Int?
    @Published private(set) var minutesToEmpty: Int?
    @Published private(set) var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Called when a state change deserves a transient alert in the island.
    var onAlert: ((BatteryAlert) -> Void)?

    private static let lowThresholds = [20, 10]

    /// Low thresholds already announced in this discharge cycle; reset when plugged in.
    private var announcedLowThresholds: Set<Int> = []
    /// Fully charged is announced once per charging session; reset when unplugged.
    private var announcedFull = false
    private var runLoopSource: CFRunLoopSource?
    private var lowPowerObserver: NSObjectProtocol?

    var level: Double { Double(percentage ?? 0) / 100 }

    init() {
        refresh(announce: false)

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let model = Unmanaged<BatteryModel>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { model.refresh(announce: true) }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = source
        }

        lowPowerObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }

    private func refresh(announce: Bool) {
        guard let description = Self.internalBatteryDescription() else {
            percentage = nil
            return
        }

        let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
        let max = description[kIOPSMaxCapacityKey] as? Int ?? 100
        let newPercentage = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
        let newPluggedIn = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let isCharged = description[kIOPSIsChargedKey] as? Bool ?? false
        let wasPluggedIn = isPluggedIn

        percentage = newPercentage
        isPluggedIn = newPluggedIn
        isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
        minutesToFull = (description[kIOPSTimeToFullChargeKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
        minutesToEmpty = (description[kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }

        var alerts: [BatteryAlert] = []
        if newPluggedIn != wasPluggedIn {
            alerts.append(newPluggedIn ? .pluggedIn : .unplugged)
        }
        if newPluggedIn {
            announcedLowThresholds.removeAll()
            if (newPercentage >= 100 || isCharged) && !announcedFull {
                announcedFull = true
                alerts.append(.fullyCharged)
            }
        } else {
            announcedFull = false
            // Only the most urgent threshold crossed since the last alert.
            if let threshold = Self.lowThresholds.last(where: { newPercentage <= $0 && !announcedLowThresholds.contains($0) }) {
                announcedLowThresholds.formUnion(Self.lowThresholds.filter { $0 >= threshold })
                alerts.append(.low(threshold: threshold))
            }
        }

        // State at launch only primes the bookkeeping above; it isn't news.
        if announce { alerts.forEach { onAlert?($0) } }
    }

    private static func internalBatteryDescription() -> [String: Any]? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            return description
        }
        return nil
    }
}
