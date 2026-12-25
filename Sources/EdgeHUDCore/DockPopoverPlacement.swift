import CoreGraphics
import Foundation

public enum DockEdgePosition: String, Equatable, Sendable {
    case bottom
    case left
    case right
}

public enum DockPopoverPlacement {
    /// Detects which screen edge hosts the macOS Dock by comparing full frame and visible frame.
    public static func detectDockPosition(screenFrame: CGRect, visibleFrame: CGRect) -> DockEdgePosition {
        let bottomInset = visibleFrame.minY - screenFrame.minY
        let leftInset = visibleFrame.minX - screenFrame.minX
        let rightInset = screenFrame.maxX - visibleFrame.maxX

        if leftInset > 8, leftInset >= bottomInset, leftInset >= rightInset {
            return .left
        }
        if rightInset > 8, rightInset >= bottomInset, rightInset > leftInset {
            return .right
        }
        return .bottom
    }

    /// Returns true if the cursor point lies in or near the macOS Dock strip so a click coordinate
    /// can be safely used as the horizontal/vertical Dock icon anchor.
    public static func isPointInDockStrip(
        _ point: CGPoint,
        screenFrame: CGRect,
        visibleFrame: CGRect
    ) -> Bool {
        guard screenFrame.contains(point) else { return false }
        switch detectDockPosition(screenFrame: screenFrame, visibleFrame: visibleFrame) {
        case .bottom:
            let dockTop = max(visibleFrame.minY + 14, screenFrame.minY + 96)
            return point.y <= dockTop
        case .left:
            let dockRight = max(visibleFrame.minX + 14, screenFrame.minX + 96)
            return point.x <= dockRight
        case .right:
            let dockLeft = min(visibleFrame.maxX - 14, screenFrame.maxX - 96)
            return point.x >= dockLeft
        }
    }

    /// Computes a clamped window frame positioned directly adjacent to the macOS Dock icon anchor,
    /// defaulting to bottom-center above the Dock when no anchor click coordinate is known.
    public static func computeFrame(
        popoverSize: CGSize,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        anchorPoint: CGPoint?
    ) -> CGRect {
        let margin: CGFloat = 14
        let usableMinX = visibleFrame.minX + margin
        let usableMaxX = visibleFrame.maxX - popoverSize.width - margin
        let usableMinY = visibleFrame.minY + margin
        let usableMaxY = visibleFrame.maxY - popoverSize.height - margin

        let clampedWidth = min(popoverSize.width, max(320, visibleFrame.width - margin * 2))
        let clampedHeight = min(popoverSize.height, max(280, visibleFrame.height - margin * 2))

        let originX: CGFloat
        let originY: CGFloat

        switch detectDockPosition(screenFrame: screenFrame, visibleFrame: visibleFrame) {
        case .bottom:
            let targetCenterX = anchorPoint?.x ?? visibleFrame.midX
            let rawX = targetCenterX - (clampedWidth / 2.0)
            originX = clamp(rawX, min: usableMinX, max: max(usableMinX, usableMaxX))
            originY = clamp(visibleFrame.minY + margin, min: usableMinY, max: max(usableMinY, usableMaxY))
        case .left:
            let targetCenterY = anchorPoint?.y ?? visibleFrame.midY
            let rawY = targetCenterY - (clampedHeight / 2.0)
            originX = clamp(visibleFrame.minX + margin, min: usableMinX, max: max(usableMinX, usableMaxX))
            originY = clamp(rawY, min: usableMinY, max: max(usableMinY, usableMaxY))
        case .right:
            let targetCenterY = anchorPoint?.y ?? visibleFrame.midY
            let rawY = targetCenterY - (clampedHeight / 2.0)
            originX = clamp(visibleFrame.maxX - clampedWidth - margin, min: usableMinX, max: max(usableMinX, usableMaxX))
            originY = clamp(rawY, min: usableMinY, max: max(usableMinY, usableMaxY))
        }

        return CGRect(x: originX, y: originY, width: clampedWidth, height: clampedHeight)
    }

    /// Computes a fixed overlay panel frame right beneath a top Menu Bar (`NSStatusBar`) icon,
    /// along with the clamped horizontal center (`capsuleCenterInPanelX`) and caret X offset
    /// (`caretOffsetFromCapsuleCenter`) so the dropped capsule sits directly under the icon.
    public static func computeTopMenuBarPlacement(
        panelSize: CGSize,
        estimatedCapsuleWidth: CGFloat,
        statusButtonRect: CGRect,
        visibleFrame: CGRect
    ) -> (panelFrame: CGRect, capsuleCenterInPanelX: CGFloat, caretOffsetX: CGFloat) {
        let margin: CGFloat = 10
        let width = min(panelSize.width, max(320, visibleFrame.width - margin * 2))
        let height = min(panelSize.height, max(240, visibleFrame.height - margin * 2))

        let rawX = statusButtonRect.midX - (width / 2.0)
        let maxX = max(visibleFrame.minX + margin, visibleFrame.maxX - width - margin)
        let originX = clamp(rawX, min: visibleFrame.minX + margin, max: maxX)

        // Position top of panel just below the Menu Bar icon / visible top edge
        let topY = min(visibleFrame.maxY, statusButtonRect.minY)
        let originY = max(visibleFrame.minY + margin, topY - height)
        let panelFrame = CGRect(x: originX, y: originY, width: width, height: height)

        let halfCap = min(width / 2.0 - 12, max(80, estimatedCapsuleWidth / 2.0))
        let buttonCenterInPanel = statusButtonRect.midX - panelFrame.minX
        let capsuleCenterInPanelX = clamp(
            buttonCenterInPanel,
            min: halfCap + 12,
            max: max(halfCap + 12, width - halfCap - 12)
        )
        let caretOffset = clamp(
            buttonCenterInPanel - capsuleCenterInPanelX,
            min: -(halfCap - 20),
            max: halfCap - 20
        )
        return (panelFrame, capsuleCenterInPanelX, caretOffset)
    }

    private static func clamp(_ value: CGFloat, min minVal: CGFloat, max maxVal: CGFloat) -> CGFloat {
        Swift.min(Swift.max(value, minVal), maxVal)
    }
}
