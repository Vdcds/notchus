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

/// Live animated MiniCDS sprite companion rendered crisp at Retina resolution.
struct MiniCDSSpriteView: View {
    var mood: MiniCDSMood = .idleChill
    var height: CGFloat = 56
    var interactive: Bool = true

    @State private var boostMood: MiniCDSMood? = nil
    @State private var boostTask: Task<Void, Never>? = nil

    private var effectiveMood: MiniCDSMood {
        boostMood ?? mood
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: frameInterval)) { ctx in
            let tick = Int(ctx.date.timeIntervalSinceReferenceDate / frameInterval)
            let img = spriteImage(for: effectiveMood, tick: tick)

            Group {
                if let img {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(height: height)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: height * 0.4))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: height * 0.75, height: height)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard interactive else { return }
            triggerPlayfulWave()
        }
    }

    private var frameInterval: TimeInterval {
        switch effectiveMood {
        case .celebrate: return 0.18
        case .walking: return 0.11
        case .waveTalk: return 0.30
        case .sipping: return 0.42
        case .idleChill: return 0.55
        case .sleepy: return 0.75
        }
    }

    private func triggerPlayfulWave() {
        boostTask?.cancel()
        boostMood = .celebrate
        MiniCDSSpriteAtlas.shared.playSipSound()
        boostTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                boostMood = nil
            }
        }
    }

    private func spriteImage(for mood: MiniCDSMood, tick: Int) -> NSImage? {
        let atlas = MiniCDSSpriteAtlas.shared
        switch mood {
        case .idleChill:
            // Natural idle cycle: idle -> breathe -> blink -> occasional wave
            let seq: [(Int, Int)] = [
                (0, 0), (0, 0), (0, 1), (0, 0), (1, 0), (0, 0), (0, 1), (0, 0), (3, 1), (0, 0)
            ]
            let (c, r) = seq[abs(tick) % seq.count]
            return atlas.frame(sheet: "mini-me-sheet", col: c, row: r, cols: 4, rows: 2)

        case .celebrate:
            let col = abs(tick) % 4
            return atlas.frame(sheet: "mini-me-happy", col: col, row: 0, cols: 4, rows: 1)

        case .waveTalk:
            let seq: [(Int, Int)] = [(3, 1), (2, 1), (3, 1), (1, 1), (2, 1), (0, 0)]
            let (c, r) = seq[abs(tick) % seq.count]
            return atlas.frame(sheet: "mini-me-sheet", col: c, row: r, cols: 4, rows: 2)

        case .sipping:
            let idx = abs(tick) % 6
            return atlas.frame(sheet: "mini-me-sipping", col: idx % 3, row: idx / 3, cols: 3, rows: 2)

        case .walking:
            let idx = abs(tick) % 8
            return atlas.frame(sheet: "mini-me-gait", col: idx % 4, row: idx / 4, cols: 4, rows: 2)

        case .sleepy:
            let seq: [(Int, Int)] = [(2, 0), (3, 0), (3, 0), (3, 0)]
            let (c, r) = seq[abs(tick) % seq.count]
            return atlas.frame(sheet: "mini-me-sheet", col: c, row: r, cols: 4, rows: 2)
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
