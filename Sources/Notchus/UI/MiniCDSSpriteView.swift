import AppKit
import CoreGraphics
import SwiftUI

enum MiniCDSMood: Equatable {
    case idleChill
    case celebrate
    case waveTalk
    case sipping
    case walking
    case sleepy
}

/// Loads and slices exact 144×192 sprite frames from the bundled MiniCDS sprite sheets.
@MainActor
final class MiniCDSSpriteAtlas {
    static let shared = MiniCDSSpriteAtlas()

    private var sheets: [String: CGImage] = [:]
    private var frameCache: [String: NSImage] = [:]

    private init() {
        loadSheet("mini-me-sheet")
        loadSheet("mini-me-happy")
        loadSheet("mini-me-sipping")
        loadSheet("mini-me-gait")
    }

    private func resourceDirectory() -> URL? {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("MiniCDS"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        // Fallback for running unbundled swift run from repo root
        let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/MiniCDS")
        if FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        return nil
    }

    private func loadSheet(_ name: String) {
        guard let dir = resourceDirectory() else { return }
        let url = dir.appendingPathComponent("\(name).webp")
        guard let img = NSImage(contentsOf: url),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return
        }
        sheets[name] = cg
    }

    func playSipSound() {
        guard let dir = resourceDirectory() else { return }
        let url = dir.appendingPathComponent("minicds-sip.mp3")
        if let sound = NSSound(contentsOf: url, byReference: true) {
            sound.volume = 0.32
            sound.play()
        }
    }

    func frame(sheet: String, col: Int, row: Int, cols: Int, rows: Int) -> NSImage? {
        let key = "\(sheet)-\(col)-\(row)"
        if let cached = frameCache[key] { return cached }
        guard let cgSheet = sheets[sheet] else { return nil }

        let cellW = cgSheet.width / cols
        let cellH = cgSheet.height / rows
        let cropRect = CGRect(x: col * cellW, y: row * cellH, width: cellW, height: cellH)
        guard let cropped = cgSheet.cropping(to: cropRect) else { return nil }

        let ns = NSImage(cgImage: cropped, size: NSSize(width: cellW, height: cellH))
        frameCache[key] = ns
        return ns
    }
}

private struct MiniPose {
    let frame: Int
    let hold: Int
    let lean: Double
    let lift: CGFloat
    let stretch: CGFloat

    init(_ frame: Int, _ milliseconds: Int, lean: Double = 0, lift: CGFloat = 0, stretch: CGFloat = 1) {
        self.frame = frame
        hold = milliseconds
        self.lean = lean
        self.lift = lift
        self.stretch = stretch
    }
}

private extension MiniCDSMood {
    var sheet: (name: String, columns: Int, rows: Int) {
        switch self {
        case .celebrate: ("mini-me-happy", 4, 1)
        case .sipping: ("mini-me-sipping", 3, 2)
        case .walking: ("mini-me-gait", 4, 2)
        default: ("mini-me-sheet", 4, 2)
        }
    }

    // Use a consistent stance within a loop. The blink is brief, the resting
    // poses are held, and the wave has anticipation, lift and a soft landing.
    var poses: [MiniPose] {
        switch self {
        case .idleChill:
            [
                MiniPose(0, 1540, lean: 0.7, stretch: 1.025), MiniPose(0, 1260),
                MiniPose(1, 125, stretch: 0.98), MiniPose(0, 1700, lean: -0.9, stretch: 1.025),
                MiniPose(0, 1590), MiniPose(0, 1380, stretch: 1.02), MiniPose(1, 115), MiniPose(0, 920)
            ]
        case .celebrate:
            [
                MiniPose(1, 120, lean: 2, stretch: 0.92),
                MiniPose(2, 185, lean: -5, lift: 0.10, stretch: 1.04),
                MiniPose(2, 155, lean: 3, stretch: 0.96),
                MiniPose(2, 220, lean: -3, lift: 0.035),
                MiniPose(3, 460, lean: 1.5), MiniPose(0, 220)
            ]
        case .waveTalk:
            [MiniPose(6, 230, lean: 1.5), MiniPose(7, 270, lean: -2), MiniPose(7, 240, lean: 1),
             MiniPose(6, 380), MiniPose(0, 870)]
        case .sipping:
            [MiniPose(5, 1600, stretch: 1.02), MiniPose(2, 440), MiniPose(3, 810, lean: -3),
             MiniPose(2, 290), MiniPose(4, 620, lean: 1.5), MiniPose(5, 1350), MiniPose(1, 190)]
        case .walking:
            (0..<8).map { MiniPose($0, 105, lift: $0.isMultiple(of: 2) ? 0.025 : 0) }
        case .sleepy:
            [MiniPose(3, 1850, lean: -1, stretch: 1.035), MiniPose(4, 1800, lean: 1)]
        }
    }
}

struct MiniCDSSpriteView: View {
    var mood: MiniCDSMood = .idleChill
    var height: CGFloat = 56
    var interactive: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pose: MiniPose?
    @State private var hovered = false
    @State private var reaction = 0
    @State private var celebrating = false

    private struct Playback: Equatable {
        let mood: MiniCDSMood
        let reaction: Int
        let reduced: Bool
    }

    var body: some View {
        let current = celebrating ? MiniCDSMood.celebrate : mood
        let step = pose ?? current.poses[0]
        let sheet = current.sheet
        let index = min(step.frame, sheet.rows * sheet.columns - 1)
        let playback = Playback(mood: mood, reaction: reaction, reduced: reduceMotion)
        Group {
            if let image = MiniCDSSpriteAtlas.shared.frame(sheet: sheet.name, col: index % sheet.columns,
                                                           row: index / sheet.columns, cols: sheet.columns, rows: sheet.rows) {
                Image(nsImage: image)
                    .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .transaction { $0.animation = nil }
            } else {
                Image(systemName: "sparkles").font(.system(size: height * 0.4)).foregroundStyle(.secondary)
            }
        }
        .frame(width: height * 0.75, height: height)
        .scaleEffect(x: 1, y: reduceMotion ? 1 : step.stretch, anchor: .bottom)
        .rotationEffect(.degrees(reduceMotion ? 0 : step.lean), anchor: .bottom)
        .offset(y: reduceMotion ? 0 : -step.lift * height)
        .scaleEffect(hovered && !reduceMotion ? 1.09 : 1, anchor: .bottom)
        .animation(NotchMotion.micro, value: hovered)
        .contentShape(Rectangle())
        .overlay {
            if interactive {
                NotchTrackingArea { hovered = $0 != nil }
            }
        }
        .onTapGesture { react() }
        .accessibilityElement()
        .accessibilityLabel("MiniCDS")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { react() }
        .accessibilityHidden(!interactive)
        .allowsHitTesting(interactive)
        .task(id: playback) {
            do {
                if celebrating {
                    if reduceMotion {
                        pose = MiniPose(3, 0)
                        try await Task.sleep(for: .milliseconds(850))
                    } else {
                        try await play(.celebrate)
                    }
                    celebrating = false
                }
                repeat {
                    if reduceMotion { pose = mood.poses[0]; return }
                    try await play(mood)
                } while !Task.isCancelled
            } catch { /* A new reaction, mood or visibility change cancelled playback. */ }
        }
    }

    private func react() {
        guard interactive else { return }
        if !celebrating { MiniCDSSpriteAtlas.shared.playSipSound() }
        celebrating = true
        reaction += 1
    }

    private func play(_ mood: MiniCDSMood) async throws {
        for step in mood.poses {
            try Task.checkCancellation()
            let duration = Double(step.hold) / 1000
            let animation: Animation = duration > 0.6
                ? .easeInOut(duration: duration)
                : .spring(duration: duration, bounce: 0.14)
            withAnimation(animation) { pose = step }
            try await Task.sleep(for: .milliseconds(step.hold))
        }
    }
}

/// Warm pastel tactile squircle avatar card starring MiniCDS + overlapping circular app badge (just like the reference!).
struct MiniCDSBadgeTile: View {
    let mood: MiniCDSMood
    let tileColor: Color
    let badgeSymbol: String
    var size: CGFloat = 64

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(tileColor)

                Image(nsImage: GrainTextureCache.noiseImage)
                    .resizable(resizingMode: .tile)
                    .opacity(0.14)
                    .blendMode(.overlay)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))

                MiniCDSSpriteView(mood: mood, height: size * 0.96, interactive: true)
                    .offset(y: 2)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))

            ZStack {
                Circle()
                    .fill(Color(red: 0.20, green: 0.20, blue: 0.22))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(Color.black, lineWidth: 2.2))
                Image(systemName: badgeSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .offset(x: 4, y: 4)
        }
        .frame(width: size + 4, height: size + 4)
    }
}
