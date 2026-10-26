import AppKit

/// Fallback provider for Apple Music and Spotify via Apple Events, used when MediaRemote is unavailable.
/// Polls about once a second, and only talks to players that are already running so it never launches them.
@MainActor
final class AppleScriptNowPlayingProvider: NowPlayingProvider {
    var onUpdate: ((NowPlayingInfo?) -> Void)?

    private struct Player {
        let bundleIdentifier: String
        /// Returns {"stopped"} or {state, name, artist, album, duration (s), position (s), track id, artwork url?}.
        let statusSource: String
        let artworkSource: String?
    }

    private static let players = [
        Player(bundleIdentifier: "com.apple.Music", statusSource: """
            tell application id "com.apple.Music"
                with timeout of 2 seconds
                    if player state is stopped then return {"stopped"}
                    set t to current track
                    set s to "paused"
                    if player state is playing then set s to "playing"
                    return {s, name of t, artist of t, album of t, duration of t, player position, persistent ID of t, ""}
                end timeout
            end tell
            """, artworkSource: """
            tell application id "com.apple.Music"
                with timeout of 2 seconds
                    return raw data of artwork 1 of current track
                end timeout
            end tell
            """),
        Player(bundleIdentifier: "com.spotify.client", statusSource: """
            tell application id "com.spotify.client"
                with timeout of 2 seconds
                    if player state is stopped then return {"stopped"}
                    set t to current track
                    set s to "paused"
                    if player state is playing then set s to "playing"
                    return {s, name of t, artist of t, album of t, (duration of t) / 1000, player position, id of t, artwork url of t}
                end timeout
            end tell
            """, artworkSource: nil),
    ]

    private var timer: Timer?
    private var scripts: [String: NSAppleScript] = [:]
    private var lastPlayingBundleIdentifier: String?
    private var artworkTrackID: String?
    private var artwork: NSImage?

    func start() {
        poll()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func send(_ command: NowPlayingCommand) {
        guard let bundleIdentifier = activeBundleIdentifier() else { return }
        let verb: String
        switch command {
        case .togglePlayPause: verb = "playpause"
        case .nextTrack: verb = "next track"
        case .previousTrack: verb = "previous track"
        case .seek(let time): verb = "set player position to \(max(0, time))"
        }
        run("tell application id \"\(bundleIdentifier)\" to \(verb)")
        poll()
    }

    // MARK: - Polling

    private static func isRunning(_ bundleIdentifier: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    private func activeBundleIdentifier() -> String? {
        if let last = lastPlayingBundleIdentifier, Self.isRunning(last) { return last }
        return Self.players.first { Self.isRunning($0.bundleIdentifier) }?.bundleIdentifier
    }

    private func poll() {
        var best: (info: NowPlayingInfo, trackID: String, artworkURL: String, player: Player)?
        for player in Self.players where Self.isRunning(player.bundleIdentifier) {
            guard let result = run(player.statusSource), let status = parse(result, player: player) else { continue }
            // Prefer whichever is playing, then the one that played last.
            if best == nil || status.info.isPlaying
                || (best?.info.isPlaying == false && player.bundleIdentifier == lastPlayingBundleIdentifier) {
                best = (status.info, status.trackID, status.artworkURL, player)
            }
        }

        guard var best else {
            onUpdate?(nil)
            return
        }
        if best.info.isPlaying { lastPlayingBundleIdentifier = best.player.bundleIdentifier }
        updateArtwork(trackID: best.trackID, artworkURL: best.artworkURL, player: best.player)
        best.info.artwork = artwork
        onUpdate?(best.info)
    }

    private func parse(_ descriptor: NSAppleEventDescriptor, player: Player)
        -> (info: NowPlayingInfo, trackID: String, artworkURL: String)?
    {
        guard descriptor.numberOfItems >= 8, descriptor.atIndex(1)?.stringValue != "stopped" else { return nil }
        let string = { (index: Int) in descriptor.atIndex(index)?.stringValue ?? "" }
        let number = { (index: Int) in descriptor.atIndex(index)?.doubleValue ?? 0 }
        let info = NowPlayingInfo(
            title: string(2),
            artist: string(3),
            album: string(4),
            artwork: nil,
            isPlaying: string(1) == "playing",
            duration: number(5),
            elapsed: number(6),
            timestamp: .now,
            bundleIdentifier: player.bundleIdentifier
        )
        return info.title.isEmpty ? nil : (info, string(7), string(8))
    }

    private func updateArtwork(trackID: String, artworkURL: String, player: Player) {
        let key = player.bundleIdentifier + trackID
        guard key != artworkTrackID else { return }
        artworkTrackID = key
        artwork = nil

        if let source = player.artworkSource {
            artwork = run(source).flatMap { NSImage(data: $0.data) }
        } else if let url = URL(string: artworkURL), url.scheme == "https" {
            Task { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let image = NSImage(data: data),
                      let self, self.artworkTrackID == key else { return }
                self.artwork = image
                self.poll()
            }
        }
    }

    @discardableResult
    private func run(_ source: String) -> NSAppleEventDescriptor? {
        let script = scripts[source] ?? NSAppleScript(source: source)
        scripts[source] = script
        var error: NSDictionary?
        let result = script?.executeAndReturnError(&error)
        if let error {
            NSLog("DynamicIsle: AppleScript error: \(error)")
            return nil
        }
        return result
    }
}
