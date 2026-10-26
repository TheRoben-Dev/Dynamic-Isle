import AppKit
import ServiceManagement
import SwiftUI

/// The settings window. The app is an agent (no Dock icon), so it activates itself to bring the window forward.
@MainActor
final class SettingsWindowController {
    private let widgets: IslandModels
    private let loginItem: LoginItemController
    private var window: NSWindow?

    init(widgets: IslandModels, loginItem: LoginItemController) {
        self.widgets = widgets
        self.loginItem = loginItem
    }

    func show(pane: SettingsPane? = nil) {
        if let pane { widgets.settings.selectedPane = pane }
        let window = self.window ?? makeWindow()
        self.window = window
        loginItem.refresh()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let view = SettingsView(settings: widgets.settings, calendar: widgets.calendar, loginItem: loginItem)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Dynamic Isle Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unifiedCompact
        window.setContentSize(NSSize(width: 760, height: 560))
        window.contentMinSize = NSSize(width: 720, height: 520)
        window.isReleasedWhenClosed = false
        // Debugging aid for screenshots: `-debugSettingsAppearance dark` (or light) overrides the system look.
        if let name = UserDefaults.standard.string(forKey: "debugSettingsAppearance") {
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
        }
        window.center()
        return window
    }
}

/// Launch at login via SMAppService. An ad-hoc-signed build outside /Applications may be refused;
/// the error is shown instead of failing silently.
@MainActor
final class LoginItemController: ObservableObject {
    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var errorMessage: String?

    var isEnabled: Bool { status == .enabled || status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            let location = Bundle.main.bundleURL.path.hasPrefix("/Applications/") ? ""
                : " Move Dynamic Isle to the Applications folder and try again."
            errorMessage = error.localizedDescription + location
        }
        refresh()
    }

    var statusText: String {
        switch status {
        case .enabled: "Dynamic Isle opens when you log in."
        case .requiresApproval: "Waiting for approval in System Settings › General › Login Items."
        // macOS reports "not found" for an app that has simply never been registered.
        case .notRegistered, .notFound: "Off."
        @unknown default: "Unknown status."
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
