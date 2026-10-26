import AppKit
import QuickLookThumbnailing

/// A file parked on the shelf. We're not sandboxed, so a plain file URL is enough.
struct ShelfItem: Identifiable, Equatable {
    let url: URL
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

/// Files dropped onto the island, kept across relaunches.
@MainActor
final class ShelfModel: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []
    /// QuickLook thumbnails, filled in asynchronously; tiles show the Finder icon until one arrives.
    @Published private(set) var thumbnails: [URL: NSImage] = [:]

    private static let defaultsKey = "shelfItems"
    private static let thumbnailSize = CGSize(width: 80, height: 80)

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let paths = defaults.stringArray(forKey: Self.defaultsKey) ?? []
        // Drop entries whose files were moved or deleted since last launch.
        items = paths
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map { ShelfItem(url: URL(fileURLWithPath: $0)) }
        if items.count != paths.count { save() }
        items.forEach(loadThumbnail)
    }

    func add(_ urls: [URL]) {
        let existing = Set(items.map(\.url))
        let newItems = urls
            .filter(\.isFileURL)
            .map { ShelfItem(url: $0.standardizedFileURL) }
            .filter { !existing.contains($0.url) }
        guard !newItems.isEmpty else { return }
        items.append(contentsOf: newItems)
        save()
        newItems.forEach(loadThumbnail)
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0 == item }
        thumbnails[item.url] = nil
        save()
    }

    func clear() {
        items.removeAll()
        thumbnails.removeAll()
        save()
    }

    func open(_ item: ShelfItem) {
        NSWorkspace.shared.open(item.url)
    }

    func showInFinder(_ item: ShelfItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func icon(for item: ShelfItem) -> NSImage {
        thumbnails[item.url] ?? NSWorkspace.shared.icon(forFile: item.url.path)
    }

    // MARK: - Private

    private func save() {
        defaults.set(items.map(\.url.path), forKey: Self.defaultsKey)
    }

    private func loadThumbnail(for item: ShelfItem) {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(fileAt: item.url, size: Self.thumbnailSize,
                                                   scale: scale, representationTypes: .thumbnail)
        Task { [weak self] in
            guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
                  let self, self.items.contains(item) else { return }
            self.thumbnails[item.url] = representation.nsImage
        }
    }
}
