import AppKit
import CoreGraphics
import EdgeHUDCore

@MainActor
enum LiveDockIconRenderer {
    /// Renders a macOS squircle icon featuring the glowing white center orb
    /// surrounded by live colored progress arcs for the user's active AI models.
    static func updateDockTile(plans: [SubscriptionPlan]) {
        let img = renderIcon(plans: plans, size: 256)
        NSApp.applicationIconImage = img
        NSApp.dockTile.display()
    }

    /// Renders a crisp circular orb + segmented live arcs icon sized for the top macOS Menu Bar.
    static func renderMenuBarIcon(plans: [SubscriptionPlan]) -> NSImage {
        let size: CGFloat = 20
        let image = NSImage(size: CGSize(width: size, height: size))
        image.lockFocus()
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return image
        }

        let center = CGPoint(x: size * 0.5, y: size * 0.5)
        let badgeRect = CGRect(x: 1, y: 1, width: size - 2, height: size - 2)

        // Subtle dark circular backing so the white orb & colored rings pop on both Light and Dark menu bars
        ctx.saveGState()
        ctx.setFillColor(NSColor(red: 0.055, green: 0.071, blue: 0.106, alpha: 0.90).cgColor)
        ctx.fillEllipse(in: badgeRect)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.22).cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokeEllipse(in: badgeRect)
        ctx.restoreGState()

        let ringRadius: CGFloat = 6.2
        let arcWidth: CGFloat = 1.8
        let activePlans = Array(plans.filter { $0.showInDock && !$0.isPaused }.prefix(6))

        if activePlans.isEmpty {
            ctx.saveGState()
            ctx.setLineCap(.round)
            ctx.setLineWidth(arcWidth)
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor)
            ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        } else {
            let count = activePlans.count
            let gapRadians: CGFloat = count == 1 ? 0 : 0.28
            let slotSpan = ((CGFloat.pi * 2) - gapRadians * CGFloat(count)) / CGFloat(count)

            for (index, plan) in activePlans.enumerated() {
                let startAngle = (CGFloat.pi / 2.0) - CGFloat(index) * (slotSpan + gapRadians)
                let trackEnd = startAngle - slotSpan
                let fillFraction = max(0.14, CGFloat(plan.clampedPercent) / 100.0)
                let fillEnd = startAngle - (slotSpan * fillFraction)
                let color = nsColor(fromHex: plan.colorHex)

                ctx.saveGState()
                ctx.setLineCap(.round)
                ctx.setLineWidth(arcWidth)
                ctx.setStrokeColor(color.withAlphaComponent(0.28).cgColor)
                ctx.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: trackEnd, clockwise: true)
                ctx.strokePath()

                ctx.setStrokeColor(color.cgColor)
                ctx.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: fillEnd, clockwise: true)
                ctx.strokePath()
                ctx.restoreGState()
            }
        }

        // Center white dot
        ctx.saveGState()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - 2.3, y: center.y - 2.3, width: 4.6, height: 4.6))
        ctx.restoreGState()

        image.isTemplate = false
        return image
    }

    static func renderIcon(plans: [SubscriptionPlan], size: CGFloat = 256) -> NSImage {
        let image = NSImage(size: CGSize(width: size, height: size))
        image.lockFocus()
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return image
        }

        let inset = size * 0.08
        let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
        let cornerRadius = rect.width * 0.23
        let squirclePath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        // Subtle outer drop shadow for Dock depth
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.02), blur: size * 0.05, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        ctx.addPath(squirclePath)
        ctx.setFillColor(NSColor(red: 0.055, green: 0.071, blue: 0.106, alpha: 1.0).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Inner dark gradient surface
        ctx.saveGState()
        ctx.addPath(squirclePath)
        ctx.clip()
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [
            NSColor(red: 0.10, green: 0.13, blue: 0.19, alpha: 1.0).cgColor,
            NSColor(red: 0.043, green: 0.051, blue: 0.075, alpha: 1.0).cgColor
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: size * 0.5, y: size * 0.62),
                startRadius: 0,
                endCenter: CGPoint(x: size * 0.5, y: size * 0.5),
                endRadius: rect.width * 0.72,
                options: [.drawsAfterEndLocation]
            )
        }
        ctx.restoreGState()

        // Subtle specular rim on the squircle
        ctx.saveGState()
        ctx.addPath(squirclePath)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(max(1.5, size * 0.01))
        ctx.strokePath()
        ctx.restoreGState()

        // Segmented AI subscription arcs around the central orb
        let center = CGPoint(x: size * 0.5, y: size * 0.5)
        let ringRadius = rect.width * 0.30
        let arcWidth = max(6.0, size * 0.045)

        let activeDockPlans = Array(plans.filter { $0.showInDock && !$0.isPaused }.prefix(6))
        if activeDockPlans.isEmpty {
            // Standby subtle segmented ring when no models selected yet
            ctx.saveGState()
            ctx.setLineCap(.round)
            ctx.setLineWidth(arcWidth)
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
            ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        } else {
            let count = activeDockPlans.count
            let gapRadians: CGFloat = count == 1 ? 0 : 0.22
            let totalGap = gapRadians * CGFloat(count)
            let slotSpan = ((CGFloat.pi * 2) - totalGap) / CGFloat(count)

            for (index, plan) in activeDockPlans.enumerated() {
                // Start at top (pi/2) going clockwise in CG coordinates
                let startAngle = (CGFloat.pi / 2.0) - CGFloat(index) * (slotSpan + gapRadians)
                let trackEnd = startAngle - slotSpan
                let fillFraction = max(0.08, CGFloat(plan.clampedPercent) / 100.0)
                let fillEnd = startAngle - (slotSpan * fillFraction)

                let arcColor = nsColor(fromHex: plan.colorHex)

                // Track segment
                ctx.saveGState()
                ctx.setLineCap(.round)
                ctx.setLineWidth(arcWidth)
                ctx.setStrokeColor(arcColor.withAlphaComponent(0.22).cgColor)
                ctx.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: trackEnd, clockwise: true)
                ctx.strokePath()
                ctx.restoreGState()

                // Filled usage arc
                ctx.saveGState()
                ctx.setLineCap(.round)
                ctx.setLineWidth(arcWidth)
                ctx.setStrokeColor(arcColor.cgColor)
                ctx.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: fillEnd, clockwise: true)
                ctx.strokePath()
                ctx.restoreGState()
            }
        }

        // Center glowing white orb
        let haloRadius = rect.width * 0.145
        ctx.saveGState()
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.fillEllipse(in: CGRect(
            x: center.x - haloRadius,
            y: center.y - haloRadius,
            width: haloRadius * 2,
            height: haloRadius * 2
        ))
        ctx.restoreGState()

        let coreRadius = rect.width * 0.082
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: size * 0.04, color: NSColor.white.withAlphaComponent(0.85).cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(
            x: center.x - coreRadius,
            y: center.y - coreRadius,
            width: coreRadius * 2,
            height: coreRadius * 2
        ))
        ctx.restoreGState()

        return image
    }

    private static func nsColor(fromHex hex: String) -> NSColor {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&value)
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return NSColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}
