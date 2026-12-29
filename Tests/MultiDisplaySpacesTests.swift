// swiftc -parse-as-library Sources/Notchus/Core/NotchGeometry.swift Sources/Notchus/Services/SpacesService.swift Tests/MultiDisplaySpacesTests.swift -o /tmp/multidisplay-tests && /tmp/multidisplay-tests
import CoreGraphics
import Foundation

@main
struct MultiDisplaySpacesTests {
    static func main() {
        // 1. Hover trigger must stay strictly inside its own display (never poke upward into stacked monitor)
        let builtInAppKit = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let builtInGeom = NotchGeometry(
            screenFrame: builtInAppKit,
            hasPhysicalNotch: true,
            physicalNotchWidth: 184,
            physicalNotchHeight: 32
        )
        precondition(builtInGeom.hoverTriggerRect.maxY <= builtInAppKit.maxY)
        precondition(builtInGeom.surfaceScreenRect(width: 300, height: 32, padding: 8).maxY <= builtInAppKit.maxY)
        precondition(!builtInGeom.hoverTriggerRect.contains(CGPoint(x: 735, y: 958)))
        precondition(builtInGeom.hoverTriggerRect.contains(CGPoint(x: 735, y: 940)))

        // 2. Quartz cursor targeting for stacked displays (external has negative Y in Quartz)
        let builtInCG = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let externalCG = CGRect(x: -172, y: -1080, width: 1920, height: 1080)

        // Spatial position labels
        precondition(SpaceCursorPlanner.relativePositionLabel(for: builtInCG, among: [builtInCG]) == nil)
        precondition(SpaceCursorPlanner.relativePositionLabel(for: builtInCG, among: [builtInCG, externalCG]) == "Bottom")
        precondition(SpaceCursorPlanner.relativePositionLabel(for: externalCG, among: [builtInCG, externalCG]) == "Top")

        let leftCG = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        precondition(SpaceCursorPlanner.relativePositionLabel(for: leftCG, among: [builtInCG, leftCG]) == "Left")
        precondition(SpaceCursorPlanner.relativePositionLabel(for: builtInCG, among: [builtInCG, leftCG]) == "Right")

        // Empty space on external display -> exact display center in Quartz coords
        let extCenter = SpaceCursorPlanner.targetPoint(displayBounds: externalCG)
        precondition(extCenter == CGPoint(x: 788, y: -540))
        precondition(externalCG.contains(extCenter))

        // Window sitting on external display -> center of window
        let extWin = CGRect(x: 100, y: -900, width: 800, height: 600)
        let extWinTarget = SpaceCursorPlanner.targetPoint(displayBounds: externalCG, windowBounds: extWin)
        precondition(extWinTarget == CGPoint(x: 500, y: -600))

        // Window near top edge of display -> clamped below top menu bar / notch safe inset
        let topEdgeWin = CGRect(x: 200, y: -1080, width: 600, height: 80)
        let clampedTop = SpaceCursorPlanner.targetPoint(displayBounds: externalCG, windowBounds: topEdgeWin)
        precondition(clampedTop.y >= externalCG.minY + 64)

        // Window actually on Built-in while targeting External -> falls back to External center
        let wrongDisplayWin = CGRect(x: 100, y: 100, width: 800, height: 500)
        let fallbackTarget = SpaceCursorPlanner.targetPoint(displayBounds: externalCG, windowBounds: wrongDisplayWin)
        precondition(fallbackTarget == CGPoint(x: 788, y: -540))

        // Empty space on Built-in display -> Built-in center
        let builtInCenter = SpaceCursorPlanner.targetPoint(displayBounds: builtInCG)
        precondition(builtInCenter == CGPoint(x: 735, y: 478))

        // Step delta math for Mission Control left/right navigation
        precondition(SpaceCursorPlanner.stepDelta(from: 2, to: 1) == -1)
        precondition(SpaceCursorPlanner.stepDelta(from: 1, to: 3) == 2)
        precondition(SpaceCursorPlanner.stepDelta(from: 2, to: 2) == 0)

        print("Multi-display spaces, layout labels, and cursor targeting tests passed")
    }
}
