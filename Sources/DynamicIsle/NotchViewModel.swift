import AppKit
import Combine

@MainActor
final class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    /// Cursor is over the collapsed island; it grows slightly as instant feedback before opening.
    @Published var isPeeking = false
    @Published var geometry: NotchGeometry?

    let expandedSize = CGSize(width: 560, height: 190)
    private let peekGrowth = CGSize(width: 18, height: 4)

    var collapsedSize: CGSize {
        geometry?.collapsedSize ?? NotchGeometry.fallbackSize
    }

    var currentSize: CGSize {
        if isExpanded { return expandedSize }
        if isPeeking {
            return CGSize(width: collapsedSize.width + peekGrowth.width,
                          height: collapsedSize.height + peekGrowth.height)
        }
        return collapsedSize
    }

    var hasNotch: Bool {
        geometry?.hasNotch ?? false
    }
}
