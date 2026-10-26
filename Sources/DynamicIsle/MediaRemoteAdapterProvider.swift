import AppKit

/// System-wide now playing info via the bundled mediaremote-adapter.
/// Since macOS 15.4 MediaRemote only answers entitled processes; `/usr/bin/perl` is one,
/// so the adapter script loads a helper framework into it and streams JSON lines to stdout.
@MainActor
final class MediaRemoteAdapterProvider: NowPlayingProvider {
    var onUpdate: ((NowPlayingInfo?) -> Void)?

    private static let perl = URL(fileURLWithPath: "/usr/bin/perl")

    private let scriptPath: String
    private let frameworkPath: String
    private let testClientPath: String
    private var process: Process?
    private var isRunning = false
    private var buffer = Data()
    /// Merged stream state; diff payloads are applied on top of the last full payload.
    private var state: [String: Any] = [:]
    private var artwork: NSImage?

    /// Returns nil when the adapter files aren't bundled in the app's resources.
    init?(bundle: Bundle = .main) {
        guard let resources = bundle.resourceURL else { return nil }
        scriptPath = resources.appendingPathComponent("mediaremote-adapter.pl").path
        frameworkPath = resources.appendingPathComponent("MediaRemoteAdapter.framework").path
        testClientPath = resources.appendingPathComponent("MediaRemoteAdapterTestClient").path
        let fileManager = FileManager.default
        guard [scriptPath, frameworkPath, testClientPath].allSatisfy(fileManager.fileExists(atPath:)) else {
            return nil
        }
    }

    /// Runs the adapter's self-test; exit code 0 means MediaRemote access works on this macOS version.
    func isFunctional() async -> Bool {
        let process = makeProcess(["test"])
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return await withCheckedContinuation { continuation in
            process.terminationHandler = { process in
                continuation.resume(returning: process.terminationReason == .exit && process.terminationStatus == 0)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: false)
                return
            }
            // Don't let a hung test block Now Playing forever.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                if process.isRunning { process.terminate() }
            }
        }
    }

    func start() {
        isRunning = true
        killOrphanedStreams()
        launchStream()
    }

    /// Streams left behind by an earlier run that was killed or crashed (their parent is now launchd).
    private func killOrphanedStreams() {
        let pkill = Process()
        pkill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        pkill.arguments = ["-P", "1", "-f", scriptPath]
        try? pkill.run()
        pkill.waitUntilExit()
    }

    func stop() {
        isRunning = false
        process?.terminate()
        process = nil
    }

    func send(_ command: NowPlayingCommand) {
        let arguments: [String]
        switch command {
        case .togglePlayPause: arguments = ["send", "2"]
        case .nextTrack: arguments = ["send", "4"]
        case .previousTrack: arguments = ["send", "5"]
        case .seek(let time): arguments = ["seek", String(Int(max(0, time) * 1_000_000))]
        }
        let process = makeProcess(arguments)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    // MARK: - Stream

    private func makeProcess(_ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = Self.perl
        process.arguments = [scriptPath, frameworkPath, testClientPath] + arguments
        return process
    }

    private func launchStream() {
        buffer.removeAll()
        state.removeAll()
        artwork = nil

        let process = makeProcess(["stream", "--micros", "--debounce=50"])
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            // Main queue keeps chunks in order.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.consume(data) }
            }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                MainActor.assumeIsolated { self?.restartIfNeeded(after: process) }
            }
        }

        do {
            try process.run()
            self.process = process
        } catch {
            NSLog("DynamicIsle: failed to launch mediaremote-adapter: \(error)")
        }
    }

    private func restartIfNeeded(after exited: Process) {
        guard isRunning, process === exited else { return }
        launchStream()
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line: Data(line))
        }
    }

    private func handle(line: Data) {
        guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let payload = message["payload"] as? [String: Any] else { return }

        if message["diff"] as? Bool == true {
            for (key, value) in payload {
                if value is NSNull { state.removeValue(forKey: key) } else { state[key] = value }
            }
        } else {
            state = payload
            artwork = nil
        }
        if payload.keys.contains("artworkData") {
            artwork = (state["artworkData"] as? String)
                .flatMap { Data(base64Encoded: $0) }
                .flatMap(NSImage.init(data:))
        }
        onUpdate?(currentInfo())
    }

    private func currentInfo() -> NowPlayingInfo? {
        guard let title = state["title"] as? String, !title.isEmpty else { return nil }
        let micros = { [state] (key: String) in (state[key] as? NSNumber)?.doubleValue ?? 0 }
        let timestampMicros = micros("timestampEpochMicros")
        return NowPlayingInfo(
            title: title,
            artist: state["artist"] as? String ?? "",
            album: state["album"] as? String ?? "",
            artwork: artwork,
            isPlaying: state["playing"] as? Bool ?? false,
            duration: micros("durationMicros") / 1_000_000,
            elapsed: micros("elapsedTimeMicros") / 1_000_000,
            timestamp: timestampMicros > 0 ? Date(timeIntervalSince1970: timestampMicros / 1_000_000) : .now,
            bundleIdentifier: state["parentApplicationBundleIdentifier"] as? String
                ?? state["bundleIdentifier"] as? String
        )
    }
}
