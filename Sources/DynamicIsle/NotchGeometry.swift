import AppKit

/// Measures the hardware notch on a screen, or picks a pill size for screens without one.
struct NotchGeometry {
    let screenFrame: CGRect
    let hasNotch: Bool
    /// Size of the island while collapsed. Matches the notch exactly on notched screens.
    let collapsedSize: CGSize

    static let fallbackSize = CGSize(width: 200, height: 32)

    init(screen: NSScreen) {
        screenFrame = screen.frame
        let topInset = screen.safeAreaInsets.top
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            hasNotch = true
            collapsedSize = CGSize(width: screen.frame.width - left.width - right.width,
                                   height: topInset)
        } else {
            hasNotch = false
            collapsedSize = Self.fallbackSize
        }
    }

    /// Prefers the built-in notched display, otherwise the main screen.
    static func preferredScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// A rect of the given size hanging from the top center of the screen, in global screen coordinates.
    /// It extends a few points above the screen edge so the cursor pinned at the very top still counts.
    func hotZone(for size: CGSize, horizontalSlop: CGFloat = 0) -> CGRect {
        CGRect(x: screenFrame.midX - size.width / 2 - horizontalSlop,
               y: screenFrame.maxY - size.height,
               width: size.width + horizontalSlop * 2,
               height: size.height + 4)
    }
}
