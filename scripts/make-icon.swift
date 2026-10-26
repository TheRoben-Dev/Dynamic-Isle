// Renders the app icon (a blue-violet tile with the island and a live activity) into Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift
import AppKit

let canvas: CGFloat = 1024
// macOS icon grid: the tile is 824pt with ~185pt corners, centered with room for the shadow.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)

func render(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)

    // Tile with a soft drop shadow.
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    context.addPath(tilePath)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 0.40, green: 0.62, blue: 0.98, alpha: 1).cgColor,
        NSColor(red: 0.62, green: 0.42, blue: 0.94, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: tile.minX, y: tile.maxY),
                               end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
    // A gentle highlight across the top.
    let highlight = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor,
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(highlight, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.midY),
                               options: [])

    // The island hanging from the top edge, with notch-style ears.
    let island = CGRect(x: 232, y: tile.maxY - 200, width: 560, height: 200)
    let ear: CGFloat = 26, radius: CGFloat = 92
    let path = CGMutablePath()
    path.move(to: CGPoint(x: island.minX - ear, y: island.maxY))
    path.addQuadCurve(to: CGPoint(x: island.minX, y: island.maxY - ear), control: CGPoint(x: island.minX, y: island.maxY))
    path.addLine(to: CGPoint(x: island.minX, y: island.minY + radius))
    path.addQuadCurve(to: CGPoint(x: island.minX + radius, y: island.minY), control: CGPoint(x: island.minX, y: island.minY))
    path.addLine(to: CGPoint(x: island.maxX - radius, y: island.minY))
    path.addQuadCurve(to: CGPoint(x: island.maxX, y: island.minY + radius), control: CGPoint(x: island.maxX, y: island.minY))
    path.addLine(to: CGPoint(x: island.maxX, y: island.maxY - ear))
    path.addQuadCurve(to: CGPoint(x: island.maxX + ear, y: island.maxY), control: CGPoint(x: island.maxX, y: island.maxY))
    path.closeSubpath()
    context.addPath(path)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()

    // Live activity: artwork on the left, equalizer bars on the right.
    let artwork = CGRect(x: island.minX + 58, y: island.minY + 54, width: 92, height: 92)
    context.saveGState()
    context.addPath(CGPath(roundedRect: artwork, cornerWidth: 24, cornerHeight: 24, transform: nil))
    context.clip()
    let art = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 1.0, green: 0.55, blue: 0.35, alpha: 1).cgColor,
        NSColor(red: 0.95, green: 0.3, blue: 0.6, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(art, start: CGPoint(x: artwork.minX, y: artwork.maxY),
                               end: CGPoint(x: artwork.maxX, y: artwork.minY), options: [])
    context.restoreGState()

    let barColor = NSColor(red: 1.0, green: 0.55, blue: 0.5, alpha: 1).cgColor
    for (index, level) in [0.45, 0.9, 0.65, 1.0, 0.5].enumerated() {
        let height = 96 * level
        let bar = CGRect(x: island.maxX - 170 + CGFloat(index) * 24, y: island.minY + 100 - height / 2,
                         width: 14, height: height)
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 7, cornerHeight: 7, transform: nil))
        context.setFillColor(barColor)
        context.fillPath()
    }
    context.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        let png = render(size: points * scale).representation(using: .png, properties: [:])!
        try png.write(to: iconset.appendingPathComponent(name))
    }
}

let output = root.appendingPathComponent("Resources/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
print(iconutil.terminationStatus == 0 ? "Wrote \(output.path)" : "iconutil failed")
