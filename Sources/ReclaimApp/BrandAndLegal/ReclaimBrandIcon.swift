import AppKit
import SwiftUI

/// Renders Reclaim's native macOS squircle app icon and menu bar template glyph.
enum ReclaimBrandIcon {
    /// Generates a high-DPI `NSImage` of the Reclaim application icon.
    @MainActor
    static func appIconImage(size: CGFloat = 512) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocusFlipped(false)
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return image
        }
        drawAppIcon(in: ctx, canvasSize: size, includeDropShadow: true)
        return image
    }

    /// Generates a crisp 18x18 macOS template glyph for the MenuBarExtra.
    @MainActor
    static func menuBarTemplateImage() -> NSImage {
        let size: CGFloat = 18
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocusFlipped(false)
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return image
        }

        ctx.saveGState()
        let center = CGPoint(x: size / 2, y: size / 2)

        // Outer segmented sunburst arcs (representing analyzed disk segments)
        let outerRadius: CGFloat = 7.2
        let outerWidth: CGFloat = 2.4
        let segments: [(startDeg: CGFloat, endDeg: CGFloat)] = [
            (20, 128),
            (144, 248),
            (264, 344)
        ]

        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineWidth(outerWidth)
        ctx.setLineCap(.round)

        for seg in segments {
            let path = CGMutablePath()
            path.addArc(
                center: center,
                radius: outerRadius,
                startAngle: seg.startDeg * .pi / 180,
                endAngle: seg.endDeg * .pi / 180,
                clockwise: false
            )
            ctx.addPath(path)
            ctx.strokePath()
        }

        // Inner hub ring
        let innerRadius: CGFloat = 2.6
        let innerPath = CGMutablePath()
        innerPath.addEllipse(
            in: CGRect(
                x: center.x - innerRadius,
                y: center.y - innerRadius,
                width: innerRadius * 2,
                height: innerRadius * 2
            )
        )
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.addPath(innerPath)
        ctx.fillPath()
        ctx.restoreGState()

        image.isTemplate = true
        return image
    }

    /// CoreGraphics drawing routine shared between runtime icon rendering and `.icns` generation.
    static func drawAppIcon(in ctx: CGContext, canvasSize: CGFloat, includeDropShadow: Bool) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let margin = canvasSize * 0.088
        let iconRect = CGRect(
            x: margin,
            y: margin,
            width: canvasSize - margin * 2,
            height: canvasSize - margin * 2
        )
        let cornerRadius = iconRect.width * 0.225
        let squirclePath = CGPath(
            roundedRect: iconRect,
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )

        // 1. Ambient macOS icon shadow
        if includeDropShadow {
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -canvasSize * 0.018),
                blur: canvasSize * 0.036,
                color: CGColor(colorSpace: colorSpace, components: [0.02, 0.05, 0.14, 0.42])
            )
            if let shadowBaseColor = CGColor(colorSpace: colorSpace, components: [0.08, 0.14, 0.28, 1.0]) {
                ctx.addPath(squirclePath)
                ctx.setFillColor(shadowBaseColor)
                ctx.fillPath()
            }
            ctx.restoreGState()
        }

        // 2. Clipped squircle background gradient + subtle lighting
        ctx.saveGState()
        ctx.addPath(squirclePath)
        ctx.clip()

        let bgColors = [
            CGColor(colorSpace: colorSpace, components: [0.075, 0.125, 0.275, 1.0])!,
            CGColor(colorSpace: colorSpace, components: [0.105, 0.215, 0.445, 1.0])!,
            CGColor(colorSpace: colorSpace, components: [0.125, 0.345, 0.635, 1.0])!
        ] as CFArray
        if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(
                bgGradient,
                start: CGPoint(x: iconRect.midX, y: iconRect.minY),
                end: CGPoint(x: iconRect.midX, y: iconRect.maxY),
                options: []
            )
        }

        // Soft radial glow behind the sunburst center
        let center = CGPoint(x: iconRect.midX, y: iconRect.midY)
        let glowColors = [
            CGColor(colorSpace: colorSpace, components: [0.28, 0.72, 0.98, 0.28])!,
            CGColor(colorSpace: colorSpace, components: [0.10, 0.25, 0.55, 0.0])!
        ] as CFArray
        if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(
                glow,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: iconRect.width * 0.46,
                options: []
            )
        }

        // 3. Subtle concentric disk track rings
        let outerTrackRadius = iconRect.width * 0.34
        let middleTrackRadius = iconRect.width * 0.23
        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.09])!)
        ctx.setLineWidth(max(1.0, iconRect.width * 0.008))
        ctx.strokeEllipse(in: CGRect(
            x: center.x - outerTrackRadius,
            y: center.y - outerTrackRadius,
            width: outerTrackRadius * 2,
            height: outerTrackRadius * 2
        ))
        ctx.strokeEllipse(in: CGRect(
            x: center.x - middleTrackRadius,
            y: center.y - middleTrackRadius,
            width: middleTrackRadius * 2,
            height: middleTrackRadius * 2
        ))

        // 4. Outer sunburst ring segments (colored like Reclaim's file category map)
        struct ArcSpec {
            let startDeg: CGFloat
            let endDeg: CGFloat
            let rgba: [CGFloat]
        }

        let outerArcs: [ArcSpec] = [
            ArcSpec(startDeg: 14, endDeg: 98, rgba: [0.26, 0.80, 0.94, 0.96]),   // Sky cyan (Apps / Code)
            ArcSpec(startDeg: 105, endDeg: 174, rgba: [0.24, 0.80, 0.62, 0.96]), // Emerald (Safe / Documents)
            ArcSpec(startDeg: 181, endDeg: 238, rgba: [0.56, 0.52, 0.96, 0.95]), // Indigo violet (Media)
            ArcSpec(startDeg: 245, endDeg: 300, rgba: [0.95, 0.67, 0.25, 0.96]), // Warm amber (Developer)
            ArcSpec(startDeg: 307, endDeg: 367, rgba: [0.92, 0.43, 0.48, 0.94])  // Coral (Caches)
        ]

        let outerRingWidth = iconRect.width * 0.095
        drawArcSegments(outerArcs, center: center, radius: outerTrackRadius, lineWidth: outerRingWidth, in: ctx, colorSpace: colorSpace)

        // 5. Middle sunburst ring segments
        let middleArcs: [ArcSpec] = [
            ArcSpec(startDeg: 34, endDeg: 148, rgba: [0.45, 0.88, 0.98, 0.92]),
            ArcSpec(startDeg: 156, endDeg: 252, rgba: [0.35, 0.86, 0.70, 0.90]),
            ArcSpec(startDeg: 260, endDeg: 348, rgba: [0.98, 0.78, 0.36, 0.90]),
            ArcSpec(startDeg: 356, endDeg: 386, rgba: [0.70, 0.64, 0.98, 0.88])
        ]

        let middleRingWidth = iconRect.width * 0.074
        drawArcSegments(middleArcs, center: center, radius: middleTrackRadius, lineWidth: middleRingWidth, in: ctx, colorSpace: colorSpace)

        // 6. Central hub disc with crisp Reclaim funnel/spark motif
        let hubRadius = iconRect.width * 0.135
        let hubRect = CGRect(
            x: center.x - hubRadius,
            y: center.y - hubRadius,
            width: hubRadius * 2,
            height: hubRadius * 2
        )

        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -iconRect.width * 0.01),
            blur: iconRect.width * 0.03,
            color: CGColor(colorSpace: colorSpace, components: [0.02, 0.05, 0.14, 0.55])!
        )
        ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.09, 0.16, 0.33, 0.98])!)
        ctx.fillEllipse(in: hubRect)
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.32])!)
        ctx.setLineWidth(max(1.2, iconRect.width * 0.012))
        ctx.strokeEllipse(in: hubRect)

        // Clean geometric Reclaim funnel / layered filter bars inside the central hub
        let barColor = CGColor(colorSpace: colorSpace, components: [0.96, 0.98, 1.0, 0.96])!
        ctx.setFillColor(barColor)
        let barHeight = max(1.5, iconRect.width * 0.024)
        let corner = barHeight / 2
        let widths: [CGFloat] = [iconRect.width * 0.135, iconRect.width * 0.092, iconRect.width * 0.048]
        let yOffsets: [CGFloat] = [iconRect.width * 0.036, 0, -iconRect.width * 0.036]

        for (w, dy) in zip(widths, yOffsets) {
            let barRect = CGRect(
                x: center.x - w / 2,
                y: center.y + dy - barHeight / 2,
                width: w,
                height: barHeight
            )
            let barPath = CGPath(roundedRect: barRect, cornerWidth: corner, cornerHeight: corner, transform: nil)
            ctx.addPath(barPath)
            ctx.fillPath()
        }

        // 7. Subtle top inner highlight rim
        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.22])!)
        ctx.setLineWidth(max(1.0, iconRect.width * 0.01))
        ctx.addPath(squirclePath)
        ctx.strokePath()

        ctx.restoreGState()

        func drawArcSegments(
            _ arcs: [ArcSpec],
            center: CGPoint,
            radius: CGFloat,
            lineWidth: CGFloat,
            in ctx: CGContext,
            colorSpace: CGColorSpace
        ) {
            ctx.saveGState()
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            for arc in arcs {
                let path = CGMutablePath()
                path.addArc(
                    center: center,
                    radius: radius,
                    startAngle: arc.startDeg * .pi / 180,
                    endAngle: arc.endDeg * .pi / 180,
                    clockwise: false
                )
                ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: arc.rgba)!)
                ctx.addPath(path)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
    }
}

/// Reusable SwiftUI wrapper displaying Reclaim's squircle app icon at any logical size.
struct ReclaimAppIconView: View {
    var size: CGFloat = 80

    @State private var renderedIcon: NSImage?

    var body: some View {
        Group {
            if let renderedIcon {
                Image(nsImage: renderedIcon)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
            } else {
                Image(nsImage: ReclaimBrandIcon.appIconImage(size: max(128, size * 2)))
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
            }
        }
        .frame(width: size, height: size)
        .task(id: size) {
            renderedIcon = ReclaimBrandIcon.appIconImage(size: max(128, size * 2))
        }
        .accessibilityLabel("Reclaim application icon")
    }
}
