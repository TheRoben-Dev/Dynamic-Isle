import Foundation

/// The widget models shared by the island's views, bundled so new widgets don't widen every initializer.
@MainActor
struct IslandModels {
    let settings = SettingsStore()
    let nowPlaying = NowPlayingModel()
    let shelf = ShelfModel()
    let battery = BatteryModel()
    let calendar = CalendarModel()
    let timer = TimerModel()
    let activities = ActivityCenter()
}
