import AppKit
import CoreGraphics
import SwiftUI

/// Generates and caches a crisp procedural monochrome film-grain CGImage once for zero-cost tactile surfaces.
enum GrainTextureCache {
    static let noiseImage: NSImage = {
        let size = 160
        let byteCount = size * size * 4
        var bytes = [UInt8](repeating: 0, count: byteCount)

        // Deterministic fast PRNG for clean organic grain (looks identical across frames, zero flicker)
        var seed: UInt64 = 0x5EED_CAFE_1234_ABCD
        func nextByte() -> UInt8 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return UInt8((seed >> 33) & 0xFF)
        }

        for i in stride(from: 0, to: byteCount, by: 4) {
            let v = nextByte()
            bytes[i] = v
            bytes[i + 1] = v
            bytes[i + 2] = v
            // Subtle alpha modulation creates organic matte paper/sandstone tooth
            bytes[i + 3] = v > 128 ? UInt8(min(255, Int(v - 128) * 2)) : UInt8(min(255, Int(128 - v)))
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
        if let provider = CGDataProvider(data: Data(bytes) as CFData),
           let cgImg = CGImage(
               width: size,
               height: size,
               bitsPerComponent: 8,
               bitsPerPixel: 32,
               bytesPerRow: size * 4,
               space: colorSpace,
               bitmapInfo: bitmapInfo,
               provider: provider,
               decode: nil,
               shouldInterpolate: false,
               intent: .defaultIntent
           ) {
            return NSImage(cgImage: cgImg, size: NSSize(width: size, height: size))
        }
        return NSImage(size: NSSize(width: 1, height: 1))
    }()
}

/// Tactile Nothing / Risograph matte textured card background with subtle radial lighting + procedural film grain.
struct TactileTexturedBackground: View {
    let baseColor: Color
    let highlightColor: Color
    var grainOpacity: Double = 0.16
    var cornerRadius: CGFloat = 16

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [highlightColor, baseColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Tiled procedural film grain overlay
            Image(nsImage: GrainTextureCache.noiseImage)
                .resizable(resizingMode: .tile)
                .opacity(grainOpacity)
                .blendMode(.overlay)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

            // Micro matte specular rim
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.105), lineWidth: 0.6)
        }
    }
}

/// Editorial dotted divider matching Nothing / Teenage Engineering stationery aesthetics.
struct EditorialDottedRule: View {
    var color: Color = Color.black.opacity(0.20)

    var body: some View {
        Canvas { ctx, size in
            let y = size.height / 2
            var x: CGFloat = 0
            while x < size.width {
                ctx.fill(
                    Path(ellipseIn: CGRect(x: x, y: y - 0.6, width: 1.2, height: 1.2)),
                    with: .color(color)
                )
                x += 4.2
            }
        }
        .frame(height: 2)
    }
}

/// Authentic Nothing-OS style 5×7 LED Dot-Matrix Digits Renderer (`0-9`, `:`, `.`).
struct DotMatrixDigits: View {
    let text: String
    var dotSize: CGFloat = 3.2
    var dotSpacing: CGFloat = 1.6
    var charSpacing: CGFloat = 5.5
    var litColor: Color = .white
    var ghostColor: Color = Color.white.opacity(0.08)
    var glowRadius: CGFloat = 3.0

    private static let glyphs: [Character: [UInt8]] = [
        // Each row is a 5-bit mask (MSB left -> LSB right), 7 rows tall
        "0": [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        "3": [0b01110, 0b10001, 0b00001, 0b00110, 0b00001, 0b10001, 0b01110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        ":": [0b00000, 0b00100, 0b00100, 0b00000, 0b00100, 0b00100, 0b00000],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00100, 0b00100]
    ]

    private func cols(for ch: Character) -> Int {
        (ch == ":" || ch == ".") ? 2 : 5
    }

    private var totalWidth: CGFloat {
        let chars = Array(text)
        var w: CGFloat = 0
        for (idx, ch) in chars.enumerated() {
            let c = CGFloat(cols(for: ch))
            w += c * dotSize + max(0, c - 1) * dotSpacing
            if idx < chars.count - 1 { w += charSpacing }
        }
        return max(1, w)
    }

    private var totalHeight: CGFloat {
        7 * dotSize + 6 * dotSpacing
    }

    var body: some View {
        Canvas { ctx, _ in
            let chars = Array(text)
            var cursorX: CGFloat = 0

            for ch in chars {
                let colCount = cols(for: ch)
                let maskRows = Self.glyphs[ch] ?? Array(repeating: 0, count: 7)

                for row in 0..<7 {
                    let bits = maskRows[row]
                    for col in 0..<colCount {
                        let bitIndex = (colCount == 2) ? (2 - col) : (4 - col)
                        let isLit = ((bits >> bitIndex) & 1) == 1
                        let x = cursorX + CGFloat(col) * (dotSize + dotSpacing)
                        let y = CGFloat(row) * (dotSize + dotSpacing)
                        let rect = CGRect(x: x, y: y, width: dotSize, height: dotSize)

                        if isLit {
                            if glowRadius > 0 {
                                let glowRect = rect.insetBy(dx: -glowRadius * 0.45, dy: -glowRadius * 0.45)
                                ctx.fill(Path(ellipseIn: glowRect), with: .color(litColor.opacity(0.24)))
                            }
                            ctx.fill(Path(ellipseIn: rect), with: .color(litColor))
                        } else if colCount == 5 {
                            ctx.fill(Path(ellipseIn: rect), with: .color(ghostColor))
                        }
                    }
                }

                cursorX += CGFloat(colCount) * dotSize + max(0, CGFloat(colCount - 1)) * dotSpacing + charSpacing
            }
        }
        .frame(width: totalWidth, height: totalHeight)
    }
}

// MARK: - Expressive Illustrated Notch Companion Mascots

enum NotchMascotKind: Equatable {
    case meetingOwl
    case t3BotHappy
    case t3BotAlert
    case timerOwl
    case reminderOwl
}

struct NotchMascotCard: View {
    let kind: NotchMascotKind
    let badgeSymbol: String
    var size: CGFloat = 62

    private var tileBackground: Color {
        switch kind {
        case .meetingOwl: return Color(red: 0.96, green: 0.80, blue: 0.71) // Warm peach blush
        case .t3BotHappy: return Color(red: 0.78, green: 0.92, blue: 0.83) // Soft sage-mint
        case .t3BotAlert: return Color(red: 0.97, green: 0.88, blue: 0.70) // Warm butter cream
        case .timerOwl: return Color(red: 0.98, green: 0.82, blue: 0.69)   // Soft apricot
        case .reminderOwl: return Color(red: 0.86, green: 0.82, blue: 0.95) // Soft lavender blush
        }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(tileBackground)

                Image(nsImage: GrainTextureCache.noiseImage)
                    .resizable(resizingMode: .tile)
                    .opacity(0.11)
                    .blendMode(.overlay)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))

                mascotCanvas
                    .frame(width: size, height: size)
            }
            .frame(width: size, height: size)

            // Cute circular mini badge overlapping bottom-right corner
            ZStack {
                Circle()
                    .fill(Color(red: 0.22, green: 0.22, blue: 0.24))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(Color.black, lineWidth: 2.2))
                Image(systemName: badgeSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .offset(x: 5, y: 5)
        }
        .frame(width: size + 4, height: size + 4)
    }

    private var mascotCanvas: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            let cx = w * 0.50

            switch kind {
            case .meetingOwl, .timerOwl, .reminderOwl:
                let bodyColor: Color = {
                    switch kind {
                    case .meetingOwl: return Color(red: 0.27, green: 0.25, blue: 0.50) // Cozy midnight indigo owl
                    case .timerOwl: return Color(red: 0.30, green: 0.26, blue: 0.48)
                    default: return Color(red: 0.32, green: 0.25, blue: 0.52)
                    }
                }()
                let wingColor = bodyColor.opacity(0.88)
                let faceCream = Color(red: 0.99, green: 0.96, blue: 0.89)
                let footGold = Color(red: 0.94, green: 0.72, blue: 0.42)

                // Little feet
                ctx.fill(Path(roundedRect: CGRect(x: cx - w * 0.16, y: h * 0.84, width: w * 0.11, height: h * 0.08), cornerRadius: 3), with: .color(footGold))
                ctx.fill(Path(roundedRect: CGRect(x: cx + w * 0.05, y: h * 0.84, width: w * 0.11, height: h * 0.08), cornerRadius: 3), with: .color(footGold))

                // Plump owl torso
                let bodyRect = CGRect(x: cx - w * 0.30, y: h * 0.44, width: w * 0.60, height: h * 0.44)
                ctx.fill(Path(ellipseIn: bodyRect), with: .color(bodyColor))

                // Plump round owl head
                let headRect = CGRect(x: cx - w * 0.33, y: h * 0.13, width: w * 0.66, height: h * 0.52)
                ctx.fill(Path(ellipseIn: headRect), with: .color(bodyColor))

                // Subtle soft belly highlight
                let bellyRect = CGRect(x: cx - w * 0.18, y: h * 0.56, width: w * 0.36, height: h * 0.24)
                ctx.fill(Path(ellipseIn: bellyRect), with: .color(Color.white.opacity(0.08)))

                // Cute heart-shaped cream face mask (two overlapping circles + chin)
                let leftMask = CGRect(x: cx - w * 0.24, y: h * 0.23, width: w * 0.27, height: h * 0.30)
                let rightMask = CGRect(x: cx - w * 0.03, y: h * 0.23, width: w * 0.27, height: h * 0.30)
                let chinMask = CGRect(x: cx - w * 0.18, y: h * 0.34, width: w * 0.36, height: h * 0.22)
                ctx.fill(Path(ellipseIn: leftMask), with: .color(faceCream))
                ctx.fill(Path(ellipseIn: rightMask), with: .color(faceCream))
                ctx.fill(Path(ellipseIn: chinMask), with: .color(faceCream))

                // Expressive shiny eyes
                let eyeColor = Color(red: 0.16, green: 0.15, blue: 0.32)
                let lEye = CGRect(x: cx - w * 0.16, y: h * 0.33, width: w * 0.11, height: h * 0.13)
                let rEye = CGRect(x: cx + w * 0.05, y: h * 0.33, width: w * 0.11, height: h * 0.13)
                ctx.fill(Path(ellipseIn: lEye), with: .color(eyeColor))
                ctx.fill(Path(ellipseIn: rEye), with: .color(eyeColor))

                // Catchlights in eyes
                ctx.fill(Path(ellipseIn: CGRect(x: lEye.minX + 2.2, y: lEye.minY + 1.8, width: 3.0, height: 3.0)), with: .color(.white))
                ctx.fill(Path(ellipseIn: CGRect(x: rEye.minX + 2.2, y: rEye.minY + 1.8, width: 3.0, height: 3.0)), with: .color(.white))

                // Tiny cute beak
                var beak = Path()
                beak.move(to: CGPoint(x: cx - w * 0.04, y: h * 0.45))
                beak.addLine(to: CGPoint(x: cx + w * 0.04, y: h * 0.45))
                beak.addLine(to: CGPoint(x: cx, y: h * 0.51))
                beak.closeSubpath()
                ctx.fill(beak, with: .color(footGold))

                // Cozy little waving wing on right
                let wingRect = CGRect(x: cx + w * 0.15, y: h * 0.52, width: w * 0.20, height: h * 0.28)
                ctx.fill(Path(ellipseIn: wingRect), with: .color(wingColor))
                ctx.stroke(Path(ellipseIn: wingRect), with: .color(Color.white.opacity(0.14)), lineWidth: 0.8)

            case .t3BotHappy, .t3BotAlert:
                // Cute rounded Apple-style Agent Bot companion
                let shellColor = Color(red: 0.16, green: 0.18, blue: 0.24)
                let visorColor = Color(red: 0.07, green: 0.08, blue: 0.11)
                let eyeGlow = (kind == .t3BotAlert) ? NotchTheme.amber : NotchTheme.emerald

                // Antenna
                var stem = Path()
                stem.move(to: CGPoint(x: cx, y: h * 0.24))
                stem.addLine(to: CGPoint(x: cx, y: h * 0.13))
                ctx.stroke(stem, with: .color(shellColor), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 4, y: h * 0.09, width: 8, height: 8)), with: .color(eyeGlow))

                // Rounded bot head
                let head = CGRect(x: cx - w * 0.34, y: h * 0.23, width: w * 0.68, height: h * 0.52)
                ctx.fill(Path(roundedRect: head, cornerRadius: w * 0.20), with: .color(shellColor))

                // Glossy visor
                let visor = CGRect(x: cx - w * 0.26, y: h * 0.33, width: w * 0.52, height: h * 0.30)
                ctx.fill(Path(roundedRect: visor, cornerRadius: w * 0.12), with: .color(visorColor))

                // Expressive glowing eyes
                if kind == .t3BotHappy {
                    // Happy curved ^ ^ eyes
                    for offsetX in [-w * 0.11, w * 0.11] {
                        var arc = Path()
                        arc.addArc(
                            center: CGPoint(x: cx + offsetX, y: h * 0.49),
                            radius: w * 0.065,
                            startAngle: .degrees(200),
                            endAngle: .degrees(340),
                            clockwise: false
                        )
                        ctx.stroke(arc, with: .color(eyeGlow), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    }
                } else {
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - w * 0.15, y: h * 0.43, width: w * 0.09, height: w * 0.09)), with: .color(eyeGlow))
                    ctx.fill(Path(ellipseIn: CGRect(x: cx + w * 0.06, y: h * 0.43, width: w * 0.09, height: w * 0.09)), with: .color(eyeGlow))
                }

                // Little shoulders
                let body = CGRect(x: cx - w * 0.22, y: h * 0.72, width: w * 0.44, height: h * 0.18)
                ctx.fill(Path(roundedRect: body, cornerRadius: w * 0.09), with: .color(shellColor.opacity(0.85)))
            }
        }
    }
}


/// A small layered landscape for the focus companion and desktop thumbnails.
struct RidgeLandscape: View {
    var phase: Double = 0
    var tint: Color = NotchTheme.accent

    var body: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            let sun = CGPoint(x: width * (0.75 + 0.08 * sin(phase)), y: height * 0.36)
            let sky = Path(CGRect(origin: .zero, size: size))
            context.fill(sky, with: .radialGradient(
                Gradient(colors: [tint.opacity(0.54), tint.opacity(0.14), .clear]),
                center: sun, startRadius: 0, endRadius: width * 0.82))
            let radius = height * 0.093
            context.fill(Path(ellipseIn: CGRect(x: sun.x - radius, y: sun.y - radius,
                                                width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.84)))
            for layer in 0..<4 {
                let n = Double(layer)
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: height))
                for x in stride(from: 0.0, through: width + 1, by: 1) {
                    let t = x / max(width, 1)
                    let a = phase + n * 2.3
                    let swell = sin(t * 5.7 + a) * 0.097 + cos(t * 13 - a) * 0.027
                    let texture = sin(t * 52 + n) * 0.006 + cos(t * 91 - n) * 0.003
                    let y = height * (0.54 + n * 0.125 + swell + texture)
                    ridge.addLine(to: CGPoint(x: x, y: y))
                }
                ridge.addLine(to: CGPoint(x: width, y: height))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(NotchTheme.graphite))
                context.fill(ridge, with: .color(tint.opacity(0.30 - 0.096 * n)))
            }
        }
        .overlay {
            Image(nsImage: GrainTextureCache.noiseImage).resizable(resizingMode: .tile)
                .blendMode(.overlay).opacity(0.13)
        }
        .background(NotchTheme.graphite)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
