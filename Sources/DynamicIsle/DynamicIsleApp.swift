import AppKit
import Combine

@main
enum DynamicIsleApp {
    // NSApplication.delegate is weak, so keep the delegate alive here.
    private static var delegate: AppDelegate?

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = NotchViewModel()
    private let nowPlaying = NowPlayingModel()
    private let shelf = ShelfModel()
    private var cancellables: Set<AnyCancellable> = []
    private var windowController: NotchWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpStatusItem()
        let controller = NotchWindowController(model: model, nowPlaying: nowPlaying, shelf: shelf)
        controller.show()
        windowController = controller

        nowPlaying.$isLiveActivityActive
            .removeDuplicates()
            .sink { [model] active in model.showsLiveActivity = active }
            .store(in: &cancellables)
        Task { await nowPlaying.start() }
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                     accessibilityDescription: "Dynamic Isle")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Quit Dynamic Isle",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }
}
