import AppKit

/// A snapshot of the current media session, as reported by a provider.
struct NowPlayingInfo {
    var title: String
    var artist: String
    var album: String
    var artwork: NSImage?
    var isPlaying: Bool
    var duration: TimeInterval
    /// Elapsed time at `timestamp`; the model interpolates from there while playing.
    var elapsed: TimeInterval
    var timestamp: Date
    var bundleIdentifier: String?
}

enum NowPlayingCommand {
    case togglePlayPause
    case nextTrack
    case previousTrack
    case seek(to: TimeInterval)
}

/// A source of now playing information that can also control playback.
@MainActor
protocol NowPlayingProvider: AnyObject {
    /// Called with the latest state, or nil when nothing is playing.
    var onUpdate: ((NowPlayingInfo?) -> Void)? { get set }
    func start()
    func stop()
    func send(_ command: NowPlayingCommand)
}
