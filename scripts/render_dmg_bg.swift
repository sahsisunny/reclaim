import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: render_dmg_bg.swift <output_png_path> [scale] [subtitle_line_2]\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let width: CGFloat = 660
let height: CGFloat = 420
let scale: CGFloat = CommandLine.arguments.count >= 3 ? (CGFloat(Double(CommandLine.arguments[2]) ?? 2.0)) : 2.0
let subtitleLine2: String = CommandLine.arguments.count >= 4 && !CommandLine.arguments[3].isEmpty
    ? CommandLine.arguments[3]
    : "If prompted on first open, allow in System Settings \u{2192} Privacy & Security."

let pixelW = Int(width * scale)
let pixelH = Int(height * scale)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelW,
    pixelsHigh: pixelH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    exit(1)
}
rep.size = NSSize(width: width, height: height)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Deep slate-navy gradient matching Reclaim branding
let bgRect = NSRect(x: 0, y: 0, width: width, height: height)
let gradient = NSGradient(
    colors: [
        NSColor(calibratedRed: 0.04, green: 0.07, blue: 0.14, alpha: 1.0),
        NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.27, alpha: 1.0),
        NSColor(calibratedRed: 0.05, green: 0.09, blue: 0.18, alpha: 1.0)
    ]
)!
gradient.draw(in: bgRect, angle: -35)

// Subtle cyan glow behind the center arrow
let glowCenter = NSPoint(x: width / 2, y: 195)
if let glow = NSGradient(
    colors: [
        NSColor(calibratedRed: 0.13, green: 0.83, blue: 0.93, alpha: 0.16),
        NSColor(calibratedRed: 0.13, green: 0.83, blue: 0.93, alpha: 0.0)
    ]
) {
    glow.draw(fromCenter: glowCenter, radius: 0, toCenter: glowCenter, radius: 220, options: [])
}

// Header title
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 26, weight: .semibold),
    .foregroundColor: NSColor.white.withAlphaComponent(0.95)
]
let title = NSAttributedString(string: "Reclaim", attributes: titleAttrs)
let titleSize = title.size()
title.draw(at: NSPoint(x: (width - titleSize.width) / 2, y: 356))

// Subtitle line 1
let subAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 13, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.75)
]
let subtitle = NSAttributedString(string: "Drag Reclaim into Applications to install", attributes: subAttrs)
let subSize = subtitle.size()
subtitle.draw(at: NSPoint(x: (width - subSize.width) / 2, y: 330))

// Subtitle line 2
let sub2Attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.55)
]
let subtitle2 = NSAttributedString(string: subtitleLine2, attributes: sub2Attrs)
let sub2Size = subtitle2.size()
subtitle2.draw(at: NSPoint(x: (width - sub2Size.width) / 2, y: 308))

// Subtle rounded drop-zone card behind icons
let cardRect = NSRect(x: 72, y: 74, width: width - 144, height: 215)
let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 20, yRadius: 20)
NSColor.white.withAlphaComponent(0.045).setFill()
cardPath.fill()
NSColor.white.withAlphaComponent(0.11).setStroke()
cardPath.lineWidth = 1
cardPath.stroke()

// Center arrow between Reclaim.app (185, 225) and Applications (475, 225)
let arrowY: CGFloat = 195
let arrowPath = NSBezierPath()
arrowPath.move(to: NSPoint(x: 288, y: arrowY))
arrowPath.line(to: NSPoint(x: 372, y: arrowY))
arrowPath.move(to: NSPoint(x: 360, y: arrowY + 10))
arrowPath.line(to: NSPoint(x: 372, y: arrowY))
arrowPath.line(to: NSPoint(x: 360, y: arrowY - 10))
arrowPath.lineWidth = 2.5
arrowPath.lineCapStyle = .round
arrowPath.lineJoinStyle = .round
NSColor(calibratedRed: 0.20, green: 0.81, blue: 0.95, alpha: 0.90).setStroke()
arrowPath.stroke()

// Footer privacy note
let footerAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.45)
]
let footer = NSAttributedString(
    string: "100% On-Device • Zero Telemetry • Trash-First Undo",
    attributes: footerAttrs
)
let footerSize = footer.size()
footer.draw(at: NSPoint(x: (width - footerSize.width) / 2, y: 34))

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outputPath))
