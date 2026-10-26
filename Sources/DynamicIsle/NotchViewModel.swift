import AppKit
import Combine

@MainActor
final class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    @Published var geometry: NotchGeometry?

    let expandedSize = CGSize(width: 560, height: 190)

    var collapsedSize: CGSize {
        geometry?.collapsedSize ?? NotchGeometry.fallbackSize
    }

    var currentSize: CGSize {
        isExpanded ? expandedSize : collapsedSize
    }

    var hasNotch: Bool {
        geometry?.hasNotch ?? false
    }
}
