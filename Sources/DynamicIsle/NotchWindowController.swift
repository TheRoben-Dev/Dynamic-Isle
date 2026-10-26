import AppKit
import Combine
import SwiftUI

/// Owns the notch panel, keeps it positioned on the right screen, and drives hover expand/collapse.
@MainActor
final class NotchWindowController {
    /// Extra room around the expanded island so the shadow isn't clipped.
    private static let margin: CGFloat = 24

    private let model: NotchViewModel
    private let widgets: IslandModels
    private var settings: SettingsStore { widgets.settings }
    private var panel: NotchPanel?
    private var eventMonitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []
    private var expandTask: Task<Void, Never>?
    private var collapseTask: Task<Void, Never>?

    init(model: NotchViewModel, widgets: IslandModels) {
        self.model = model
        self.widgets = widgets
    }

    func show() {
        layout()
        installEventMonitors()
        // Debugging aid for screenshots: `open DynamicIsle.app --args -debugStartExpanded YES`.
        // The island collapses again on the next mouse move.
        if UserDefaults.standard.bool(forKey: "debugStartExpanded") {
            model.isExpanded = true
        }

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        })
        // Full-screen apps live in their own Space, so re-check whenever the Space or front app changes.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleFullScreenCheck() }
            })
        }

        // Settings that move or resize the panel apply right away.
        settings.$islandSize.map { _ in () }
            .merge(with: settings.$displayChoice.map { _ in () }, settings.$showOnNonNotchedDisplays.map { _ in () })
            .dropFirst(3)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.layout() }
            .store(in: &cancellables)
        settings.$hideInFullScreen
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleFullScreenCheck() }
            .store(in: &cancellables)
    }

    // MARK: - Layout

    private func layout() {
        guard let screen = NotchGeometry.screen(for: settings.displayChoice),
              settings.showOnNonNotchedDisplays || screen.safeAreaInsets.top > 0 else {
            panel?.orderOut(nil)
            model.geometry = nil
            return
        }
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
        let hostingView = FirstMouseHostingView(rootView: NotchView(model: model, settings: settings, widgets: widgets))
        // Keep SwiftUI from resizing the panel; the island animates inside a fixed canvas.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        return panel
    }

    // MARK: - Full screen

    private func scheduleFullScreenCheck() {
        // Space switches animate; look once they've settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated { self?.updateFullScreenState() }
        }
    }

    private func updateFullScreenState() {
        guard let geometry = model.geometry else { return }
        let hidden = settings.hideInFullScreen && Self.isFullScreenAppFrontmost(on: geometry.screenFrame)
        guard hidden != model.isHiddenForFullScreen else { return }
        model.isHiddenForFullScreen = hidden
        if hidden { collapseNow() }
        panel?.ignoresMouseEvents = true
    }

    /// True when the frontmost app has a window covering the whole screen, menu bar area included,
    /// which only happens in full screen. Window bounds are readable without Screen Recording permission.
    private static func isFullScreenAppFrontmost(on screenFrame: CGRect) -> Bool {
        guard let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return false }
        // Window bounds use top-left origin coordinates relative to the primary screen.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screenFrame.height
        let target = CGRect(x: screenFrame.minX, y: primaryHeight - screenFrame.maxY,
                            width: screenFrame.width, height: screenFrame.height)
        return windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == frontPID,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let boundsDictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary) else { return false }
            return bounds == target
        }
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
        // With "open on click", a click on the collapsed island (which then accepts mouse events) opens it.
        if let clickInside = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.settings.openOnClick, !self.model.isExpanded, self.isMouseInHotZone() else { return }
                self.expand()
            }
            return event
        }) {
            eventMonitors.append(clickInside)
        }
    }

    private func isMouseInHotZone() -> Bool {
        guard let geometry = model.geometry, !model.isHiddenForFullScreen else { return false }
        let size = model.isExpanded ? model.expandedSize : model.restingSize
        let slop: CGFloat = model.isExpanded ? 0 : 10
        return geometry.hotZone(for: size, horizontalSlop: slop).contains(NSEvent.mouseLocation)
    }

    /// Mouse moves, and drags from other apps (e.g. files from Finder), both open the island when they reach the notch;
    /// once the panel accepts mouse events it becomes the drop destination for the shelf.
    private func updateHover() {
        guard let panel else { return }
        let inside = isMouseInHotZone()

        panel.ignoresMouseEvents = !inside
        let shouldPeek = inside && !model.isExpanded
        if model.isPeeking != shouldPeek {
            model.isPeeking = shouldPeek
        }

        if inside {
            widgets.activities.dismissProminent()
            collapseTask?.cancel()
            collapseTask = nil
            if !model.isExpanded && expandTask == nil && !settings.openOnClick {
                expandTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(Int(self?.settings.openDelayMilliseconds ?? 80)))
                    guard !Task.isCancelled, let self else { return }
                    self.expand()
                }
            }
        } else {
            expandTask?.cancel()
            expandTask = nil
            if model.isExpanded && collapseTask == nil {
                collapseTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(Int(self?.settings.closeDelayMilliseconds ?? 250)))
                    guard !Task.isCancelled, let self else { return }
                    self.model.isExpanded = false
                    self.collapseTask = nil
                }
            }
        }
    }

    private func expand() {
        expandTask = nil
        model.isPeeking = false
        model.isExpanded = true
        if settings.hapticOnOpen {
            // Only Force Touch trackpads respond; elsewhere this does nothing.
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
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
