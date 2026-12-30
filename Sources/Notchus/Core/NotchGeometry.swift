import AppKit
import Foundation

struct NotchGeometry: Equatable {
    let screenFrame: CGRect
    let hasPhysicalNotch: Bool
    let physicalNotchWidth: CGFloat
    let physicalNotchHeight: CGFloat

    static let panelMaxWidth: CGFloat = 708
    static let panelMaxHeight: CGFloat = 416

    static let expandedWidth: CGFloat = 642
    static let expandedHeight: CGFloat = 312
    static let dropExpandedHeight: CGFloat = 342
    static let toolbarHeight: CGFloat = 38

    /// Top-center x coordinate of the screen
    var centerX: CGFloat {
        screenFrame.midX
    }

    /// Top edge of the screen in AppKit coordinates
    var topY: CGFloat {
        screenFrame.maxY
    }

    /// Fixed transparent host panel frame anchored flush to top-center of screen
    var hostPanelFrame: CGRect {
        CGRect(
            x: round(centerX - Self.panelMaxWidth / 2),
            y: round(topY - Self.panelMaxHeight),
            width: Self.panelMaxWidth,
            height: Self.panelMaxHeight
        )
    }

    /// Screen-space hit rect for triggering hover over the physical notch.
    /// Clamped vertically to `topY` so vertically stacked monitors never falsely trigger across the shared border.
    var hoverTriggerRect: CGRect {
        let width = max(physicalNotchWidth + 44, 224)
        let height = max(physicalNotchHeight + 6, 36)
        return CGRect(
            x: centerX - width / 2,
            y: topY - height,
            width: width,
            height: height
        )
    }

    /// Generous top-center screen-space rect for waking the notch while dragging files toward it.
    /// Clamped vertically to `topY` so stacked displays never falsely wake across the border.
    var dropWakeTriggerRect: CGRect {
        let width = max(physicalNotchWidth + 210, 400)
        let height = max(physicalNotchHeight + 42, 74)
        return CGRect(
            x: centerX - width / 2,
            y: topY - height,
            width: width,
            height: height
        )
    }

    /// Compute exact screen-space rect for a centered top-anchored notch surface of given size
    func surfaceScreenRect(width: CGFloat, height: CGFloat, padding: CGFloat = 0) -> CGRect {
        let w = width + padding * 2
        let h = height + padding
        return CGRect(
            x: centerX - w / 2,
            y: topY - h,
            width: w,
            height: h
        )
    }

    static func current() -> NotchGeometry {
        // Prefer the built-in display with a physical notch, else main screen
        let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen else {
            return NotchGeometry(
                screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956),
                hasPhysicalNotch: false,
                physicalNotchWidth: 184,
                physicalNotchHeight: 32
            )
        }

        let topInset = screen.safeAreaInsets.top
        let hasNotch = topInset > 0
        var notchW: CGFloat = 184
        if hasNotch,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let gap = right.minX - left.maxX
            if gap > 80 && gap < 400 {
                notchW = gap
            }
        }
        let notchH: CGFloat = hasNotch ? topInset : 30

        return NotchGeometry(
            screenFrame: screen.frame,
            hasPhysicalNotch: hasNotch,
            physicalNotchWidth: notchW,
            physicalNotchHeight: notchH
        )
    }
}
