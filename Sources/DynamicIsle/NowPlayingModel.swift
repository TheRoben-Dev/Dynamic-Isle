import AppKit
import SwiftUI

@MainActor
final class NowPlayingModel: ObservableObject {
    @Published private(set) var info: NowPlayingInfo?
    /// Average artwork color, brightened so it reads on black.
    @Published private(set) var accentColor = Color.white
    /// True while playing and for a few seconds after pausing, so the collapsed live activity doesn't flicker.
    @Published private(set) var isLiveActivityActive = false

    /// Seconds the collapsed live activity lingers after pausing.
    var pauseLinger: Double = 5
    /// Whether playback shows wings in the collapsed island at all.
    var showsWings = true {
        didSet { updateLiveActivity() }
    }

    private var isEnabled = false
    private var provider: NowPlayingProvider?
    private var lingerTask: Task<Void, Never>?

    var title: String { info?.title ?? "" }
    var artist: String { info?.artist ?? "" }
    var album: String { info?.album ?? "" }
    var artwork: NSImage? { info?.artwork }
    var isPlaying: Bool { info?.isPlaying ?? false }
    var duration: TimeInterval { info?.duration ?? 0 }
    var sourceBundleIdentifier: String? { info?.bundleIdentifier }

    /// Elapsed time interpolated locally while playing, so the UI doesn't need fast polling.
    func elapsed(at date: Date) -> TimeInterval {
        guard let info else { return 0 }
        var elapsed = info.elapsed
        if info.isPlaying { elapsed += date.timeIntervalSince(info.timestamp) }
        return info.duration > 0 ? min(max(0, elapsed), info.duration) : max(0, elapsed)
    }

    /// Starts or stops listening; a disabled widget doesn't talk to any player.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            Task { await start() }
        } else {
            provider?.stop()
            provider = nil
            apply(nil)
        }
    }

    /// Uses MediaRemote through the bundled adapter when it works on this macOS, otherwise AppleScript.
    private func start() async {
        let provider: NowPlayingProvider
        if let adapter = MediaRemoteAdapterProvider(), await adapter.isFunctional() {
            provider = adapter
        } else {
            provider = AppleScriptNowPlayingProvider()
        }
        // Disabled while the adapter's self-test ran.
        guard isEnabled, self.provider == nil else { return }
        provider.onUpdate = { [weak self] info in self?.apply(info) }
        self.provider = provider
        provider.start()
    }

    // MARK: - Commands

    func togglePlayPause() {
        // Flip locally so the button responds before the player reports back.
        if var info {
            info.elapsed = elapsed(at: .now)
            info.timestamp = .now
            info.isPlaying.toggle()
            apply(info)
        }
        provider?.send(.togglePlayPause)
    }

    func nextTrack() { provider?.send(.nextTrack) }
    func previousTrack() { provider?.send(.previousTrack) }

    func seek(to time: TimeInterval) {
        if var info {
            info.elapsed = time
            info.timestamp = .now
            apply(info)
        }
        provider?.send(.seek(to: time))
    }

    func activateSourceApp() {
        guard let bundleIdentifier = sourceBundleIdentifier else { return }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first {
            app.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    // MARK: - State

    private func apply(_ newInfo: NowPlayingInfo?) {
        if newInfo?.artwork !== info?.artwork {
            accentColor = newInfo?.artwork.flatMap(Self.accentColor(for:)) ?? .white
        }
        info = newInfo
        updateLiveActivity()
    }

    private func updateLiveActivity() {
        if !showsWings {
            lingerTask?.cancel()
            lingerTask = nil
            isLiveActivityActive = false
        } else if isPlaying {
            lingerTask?.cancel()
            lingerTask = nil
            if !isLiveActivityActive { isLiveActivityActive = true }
        } else if info == nil {
            lingerTask?.cancel()
            lingerTask = nil
            isLiveActivityActive = false
        } else if isLiveActivityActive && lingerTask == nil {
            lingerTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(self?.pauseLinger ?? 5))
                guard !Task.isCancelled, let self else { return }
                self.isLiveActivityActive = false
                self.lingerTask = nil
            }
        }
    }

    private static func accentColor(for image: NSImage) -> Color? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        let average = NSColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                              blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return Color(hue: hue, saturation: min(saturation * 1.2, 1), brightness: max(brightness, 0.75))
    }
}
