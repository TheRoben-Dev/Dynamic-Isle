import AppKit
import SwiftUI

/// Owns the notch panel, keeps it positioned on the right screen, and drives hover expand/collapse.
@MainActor
final class NotchWindowController {
    /// Extra room around the expanded island so the shadow isn't clipped.
    private static let margin: CGFloat = 24
    private static let expandDelay: Duration = .milliseconds(80)
    private static let collapseDelay: Duration = .milliseconds(250)

    private let model: NotchViewModel
    private let nowPlaying: NowPlayingModel
    private let shelf: ShelfModel
    private let battery: BatteryModel
    private let activities: ActivityCenter
    private var panel: NotchPanel?
    private var eventMonitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    private var expandTask: Task<Void, Never>?
    private var collapseTask: Task<Void, Never>?

    init(model: NotchViewModel, nowPlaying: NowPlayingModel, shelf: ShelfModel,
         battery: BatteryModel, activities: ActivityCenter) {
        self.model = model
        self.nowPlaying = nowPlaying
        self.shelf = shelf
        self.battery = battery
        self.activities = activities
    }

    func show() {
        layout()
        installEventMonitors()
        // Debugging aid for screenshots: `open DynamicIsle.app --args -debugStartExpanded YES`.
        // The island collapses again on the next mouse move.
        if UserDefaults.standard.bool(forKey: "debugStartExpanded") {
            model.isExpanded = true
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }
    }

    // MARK: - Layout

    private func layout() {
        guard let screen = NotchGeometry.preferredScreen() else { return }
        model.geometry = NotchGeometry(screen: screen)

        let size = CGSize(width: model.expandedSize.width + Self.margin * 2,
                          height: model.expandedSize.height + Self.margin)
        let frame = NSRect(x: screen.frame.midX - size.width / 2,
                           y: screen.frame.maxY - size.height,
                           width: size.width,
                           height: size.height)

        let panel = self.panel ?? makePanel(frame: frame)
        self.panel = panel
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    private func makePanel(frame: NSRect) -> NotchPanel {
        let panel = NotchPanel(contentRect: frame)
        let hostingView = FirstMouseHostingView(rootView: NotchView(model: model, nowPlaying: nowPlaying, shelf: shelf,
                                                                     battery: battery, activities: activities))
        // Keep SwiftUI from resizing the panel; the island animates inside a fixed canvas.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        return panel
    }

    // MARK: - Mouse tracking

    private func installEventMonitors() {
        let moveEvents: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]

        if let global = NSEvent.addGlobalMonitorForEvents(matching: moveEvents, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHover() }
        }) {
            eventMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: moveEvents, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.updateHover() }
            return event
        }) {
            eventMonitors.append(local)
        }
        // A click anywhere outside the expanded island closes it right away.
        if let clickOutside = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.collapseNow() }
        }) {
            eventMonitors.append(clickOutside)
        }
    }

    /// Mouse moves, and drags from other apps (e.g. files from Finder), both open the island when they reach the notch;
    /// once the panel accepts mouse events it becomes the drop destination for the shelf.
    private func updateHover() {
        guard let geometry = model.geometry, let panel else { return }
        let size = model.isExpanded ? model.expandedSize : model.restingSize
        let slop: CGFloat = model.isExpanded ? 0 : 10
        let inside = geometry.hotZone(for: size, horizontalSlop: slop).contains(NSEvent.mouseLocation)

        panel.ignoresMouseEvents = !inside
        let shouldPeek = inside && !model.isExpanded
        if model.isPeeking != shouldPeek {
            model.isPeeking = shouldPeek
        }

        if inside {
            collapseTask?.cancel()
            collapseTask = nil
            if !model.isExpanded && expandTask == nil {
                expandTask = Task { [weak self] in
                    try? await Task.sleep(for: Self.expandDelay)
                    guard !Task.isCancelled, let self else { return }
                    self.model.isPeeking = false
                    self.model.isExpanded = true
                    self.expandTask = nil
                }
            }
        } else {
            expandTask?.cancel()
            expandTask = nil
            if model.isExpanded && collapseTask == nil {
                collapseTask = Task { [weak self] in
                    try? await Task.sleep(for: Self.collapseDelay)
                    guard !Task.isCancelled, let self else { return }
                    self.model.isExpanded = false
                    self.collapseTask = nil
                }
            }
        }
    }

    private func collapseNow() {
        guard model.isExpanded else { return }
        expandTask?.cancel()
        expandTask = nil
        collapseTask?.cancel()
        collapseTask = nil
        model.isPeeking = false
        model.isExpanded = false
        panel?.ignoresMouseEvents = true
    }
}

/// The panel never becomes key, so let the first click land on buttons instead of being swallowed.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
