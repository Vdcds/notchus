import SwiftUI

/// Hardware-merged MacBook notch silhouette:
/// Concave upper-left and upper-right ears melt seamlessly into the top screen bezel,
/// while continuous bottom curves frame the floating command center.
struct NotchShape: Shape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let ear = min(topEarRadius, rect.height / 2, rect.width / 6)
        let bottom = min(bottomCornerRadius, rect.height - ear, (rect.width - ear * 2) / 2)

        var path = Path()
        // Start at top-left outer ear tip
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Concave upper-left ear curving down into the left vertical wall
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )

        // Left vertical edge down to bottom-left corner
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))

        // Bottom-left rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )

        // Bottom edge across to bottom-right corner
        path.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))

        // Bottom-right rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )

        // Right vertical edge up to concave upper-right ear
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))

        // Concave upper-right ear curving out to top-right bezel
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )

        path.closeSubpath()
        return path
    }
}
