import Foundation

struct LyricLine: Equatable, Sendable {
    let time: Double
    let text: String
}

struct TimedLyrics: Equatable, Sendable {
    let lines: [LyricLine]

    init?(_ lrc: String) {
        var offset = 0.0
        var entries = [LyricLine]()
        for row in lrc.split(whereSeparator: \.isNewline) {
            var rest = row.trimmingCharacters(in: .whitespaces)
            var times = [Double]()
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                let parts = tag.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { break }
                if parts[0].lowercased() == "offset", let ms = Double(parts[1]), ms.isFinite {
                    offset = ms / 1000
                } else if let m = Int(parts[0]), m >= 0, let s = Double(parts[1]), (0..<60).contains(s) {
                    times.append(Double(m) * 60 + s)
                } else { break }
                rest = String(rest[rest.index(after: close)...]).trimmingCharacters(in: .whitespaces)
            }
            for time in times { entries.append(LyricLine(time: time, text: rest)) }
        }
        guard entries.contains(where: { !$0.text.isEmpty }) else { return nil }
        lines = entries.sorted { $0.time < $1.time }.map {
            LyricLine(time: max(0, $0.time - offset), text: $0.text)
        }
    }

    func activeIndex(at seconds: Double) -> Int? {
        var lower = 0, upper = lines.count
        while lower < upper {
            let mid = (lower + upper) / 2
            if lines[mid].time <= seconds { lower = mid + 1 } else { upper = mid }
        }
        return lower > 0 ? lower - 1 : nil
    }
}

enum LyricsResult: Equatable, Sendable {
    case synced(TimedLyrics), plain(String), instrumental, missing
}

struct LyricsQuery: Hashable, Sendable {
    let title: String
    let artist: String
    let duration: Int?

    init(title: String, artist: String, duration: Double, isVideo: Bool = false) {
        let cleaned = title.replacingOccurrences(
            of: #"(?i)\s*[\[(][^\])]*(?:official|lyrics?|music video|visuali[sz]er|audio|hd video|4k)[^\])]*[\])]"#,
            with: "", options: .regularExpression
        ).components(separatedBy: " | ").first!.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = cleaned.replacingOccurrences(of: " – ", with: " - ")
            .replacingOccurrences(of: " — ", with: " - ").components(separatedBy: " - ")
        let performer = isVideo ? artist.replacingOccurrences(
            of: #"(?i)(?:\s*-\s*Topic|VEVO)$"#, with: "", options: .regularExpression
        ) : artist
        if parts.count == 2 && (performer.isEmpty || isVideo || parts[0].caseInsensitiveCompare(performer) == .orderedSame) {
            self.artist = parts[0]
            self.title = parts[1]
        } else {
            self.title = cleaned
            self.artist = performer
        }
        self.duration = (1...3600).contains(duration) ? Int(duration.rounded()) : nil
    }

    private func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
    }

    struct Record: Decodable {
        let trackName: String
        let artistName: String
        let duration: Double
        let instrumental: Bool
        let syncedLyrics: String?
        let plainLyrics: String?
    }

    func match(_ records: [Record]) -> LyricsResult {
        let name = normalized(title), performer = normalized(artist)
        let candidates = records.filter { record in
            let sameArtist = performer.isEmpty || normalized(record.artistName) == performer
                || record.artistName.components(separatedBy: ", ").contains { normalized($0) == performer }
            return !name.isEmpty && normalized(record.trackName) == name && sameArtist
                && (duration.map { abs(record.duration - Double($0)) <= 6 } ?? true)
        }
        if performer.isEmpty && Set(candidates.map { normalized($0.artistName) }).count > 1 { return .missing }
        let ranked = duration.map { seconds in
            candidates.sorted { abs($0.duration - Double(seconds)) < abs($1.duration - Double(seconds)) }
        } ?? candidates
        for record in ranked {
            if let raw = record.syncedLyrics, let timed = TimedLyrics(raw) { return .synced(timed) }
        }
        if let text = ranked.compactMap(\.plainLyrics).first(where: { !$0.isEmpty }) { return .plain(text) }
        return ranked.first?.instrumental == true ? .instrumental : .missing
    }
}

actor LyricsProvider {
    static let shared = LyricsProvider()
    private var cache: [LyricsQuery: LyricsResult] = [:]
    private let session = URLSession(configuration: .ephemeral)

    func lyrics(for query: LyricsQuery) async throws -> LyricsResult {
        if let cached = cache[query] { return cached }
        guard !query.title.isEmpty else { return .missing }
        var url = URLComponents(string: "https://lrclib.net/api/search")!
        var items = [URLQueryItem(name: "track_name", value: query.title)]
        if !query.artist.isEmpty { items.append(URLQueryItem(name: "artist_name", value: query.artist)) }
        url.queryItems = items
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let endpoint = url.url else { throw URLError(.badURL) }
        var request = URLRequest(url: endpoint, timeoutInterval: 10)
        request.setValue("Notchus v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev") (https://github.com/Vdcds/notchus)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        try Task.checkCancellation()
        let result = query.match(try JSONDecoder().decode([LyricsQuery.Record].self, from: data))
        if cache.count >= 24 { cache.removeAll(keepingCapacity: true) }
        if result != .missing { cache[query] = result }
        return result
    }
}
