import SwiftUI

struct LyricsView: View {
    let media: MediaService
    let size: CGSize
    let query: LyricsQuery
    @State private var result: LyricsResult?
    @State private var failed = false
    @State private var attempt = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fontSize = min(54, max(24, min(size.width * 0.035, size.height * 0.056)))
        ZStack(alignment: .leading) {
            switch result {
            case .synced(let lyrics):
                SyncedLines(media: media, lyrics: lyrics, fontSize: fontSize)
            case .plain(let text):
                VStack(alignment: .leading, spacing: 14) {
                    Label("Lyrics without timing", systemImage: "text.alignleft")
                        .font(.headline).foregroundStyle(.white.opacity(0.66))
                    ScrollView {
                        Text(verbatim: text)
                            .font(.system(size: fontSize * 0.8, weight: .semibold))
                            .lineSpacing(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 36)
                    }
                    .scrollIndicators(.hidden)
                    .mask(LyricsFade())
                }
            case .instrumental:
                message("Instrumental", symbol: "waveform", detail: "This track has no vocals.")
            case .missing:
                message("No lyrics found", symbol: "quote.bubble",
                        detail: "There’s no matching version of this track on LRCLIB.")
            case nil:
                if failed {
                    VStack(alignment: .leading, spacing: 20) {
                        message("Couldn’t load lyrics", symbol: "wifi.exclamationmark",
                                detail: "Check your connection and try again.")
                        Button("Try again") { failed = false; attempt += 1 }
                            .buttonStyle(.bordered).controlSize(.large)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        AudioEqualizerBars(isPlaying: !reduceMotion, color: .white, height: 24)
                        Text("Finding lyrics…").font(.title2.weight(.medium))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .task(id: attempt) {
            do {
                // Let a browser clock and its Media Session metadata arrive together.
                try await Task.sleep(for: .milliseconds(300))
                let answer = try await LyricsProvider.shared.lyrics(for: query)
                try Task.checkCancellation()
                withAnimation(.easeOut(duration: 0.3)) { result = answer }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private func message(_ title: String, symbol: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 33, weight: .medium))
                .foregroundStyle(.white.opacity(0.65)).padding(.bottom, 7)
            Text(title).font(.system(size: 34, weight: .bold))
            Text(detail).font(.system(size: 18, weight: .medium)).foregroundStyle(.white.opacity(0.72))
        }
    }
}

private struct LyricsFade: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: .clear, location: 0), .init(color: .white, location: 0.14),
            .init(color: .white, location: 0.83), .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
    }
}

private struct SyncedLines: View {
    let media: MediaService
    let lyrics: TimedLyrics
    let fontSize: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var current: Int?
    @State private var browsing = false
    @State private var resumeTask: Task<Void, Never>?
    @State private var manualPosition: Double?
    @State private var manualStart: Date?
    @State private var hovered: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !media.track.hasClock {
                Label(manualPosition == nil ? "Click the line you hear to start sync" : "Click a line to realign",
                      systemImage: "waveform")
                    .font(.headline).foregroundStyle(.white.opacity(0.8))
                    .padding(.bottom, 10)
            }
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(lyrics.lines.indices, id: \.self) { i in
                                line(at: i).id(i)
                            }
                        }
                        .padding(.vertical, geo.size.height * 0.48)
                    }
                    .scrollIndicators(.hidden)
                    .mask(LyricsFade())
                    .onScrollPhaseChange { _, phase in
                        if phase == .interacting || phase == .decelerating {
                            resumeTask?.cancel()
                            browsing = true
                        } else if phase == .idle && browsing {
                            resumeTask?.cancel()
                            resumeTask = Task {
                                try? await Task.sleep(for: .seconds(4))
                                guard !Task.isCancelled, current != nil else { return }
                                browsing = false
                            }
                        }
                    }
                    .onChange(of: current, initial: true) { old, new in
                        guard !browsing else { return }
                        follow(new, in: proxy, animated: old != nil)
                    }
                    .onChange(of: browsing) { _, value in
                        if !value { follow(current, in: proxy, animated: true) }
                    }
                    .onDisappear { resumeTask?.cancel() }
                }
            }
        }
        .task(id: media.track.isPlaying) {
            if let start = manualStart { manualPosition = (manualPosition ?? 0) + Date().timeIntervalSince(start) }
            manualStart = media.track.isPlaying && manualPosition != nil ? Date() : nil
            repeat {
                update()
                guard media.track.isPlaying else { break }
                try? await Task.sleep(for: .milliseconds(100))
            } while !Task.isCancelled
        }
        .onChange(of: media.liveElapsedTime) { update() }
        .onChange(of: media.track.hasClock) { _, available in
            if available { manualStart = nil; manualPosition = nil }
            update()
        }
    }

    private func update() {
        let position: Double?
        if media.track.hasClock {
            position = media.isScrubbing ? media.liveElapsedTime : media.computedElapsed(for: media.track)
        } else {
            position = manualPosition.map { $0 + (manualStart.map { Date().timeIntervalSince($0) } ?? 0) }
        }
        let next = position.flatMap(lyrics.activeIndex)
        if next != current { current = next }
    }

    private func follow(_ index: Int?, in proxy: ScrollViewProxy, animated: Bool) {
        withAnimation(animated && !reduceMotion ? .smooth(duration: 0.48) : nil) {
            proxy.scrollTo(index ?? 0, anchor: UnitPoint(x: 0.5, y: 0.44))
        }
    }

    private func line(at index: Int) -> some View {
        let entry = lyrics.lines[index]
        let focused = current == index || hovered == index
        let distance = abs(index - (current ?? 0))
        return Button {
            if media.track.hasClock {
                media.seek(to: entry.time)
            } else {
                manualPosition = entry.time
                manualStart = media.track.isPlaying ? Date() : nil
            }
            update()
            browsing = false
        } label: {
            Text(verbatim: entry.text.isEmpty ? "•••" : entry.text)
                .font(.system(size: fontSize, weight: .bold))
                .tracking(-fontSize * 0.028)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .foregroundStyle(.white.opacity(focused ? 1 : (browsing || current == nil ? 0.68 : 0.44)))
                .scaleEffect(focused ? 1 : 0.95, anchor: .leading)
                .blur(radius: !focused && !browsing && distance > 1 && current != nil ? 0.9 : 0)
                .padding(.vertical, fontSize * 0.34)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in hovered = inside ? index : (hovered == index ? nil : hovered) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: focused)
        .accessibilityHint(media.track.hasClock ? "Play from this line" : "Sync the words to this line")
        .accessibilityAddTraits(current == index ? .isSelected : [])
    }
}
