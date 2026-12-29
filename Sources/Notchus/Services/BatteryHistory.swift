import Foundation

struct BatterySample: Codable, Equatable {
    let date: Date
    let level: Int
    let pluggedIn: Bool
    // A new session starts after sleep, launch, or a power source change.
    // Historical power logs have no session and are only used for the chart.
    let session: Date?

    /// Only snap along a visible line or within a few pixels of its endpoints.
    static func nearest(to date: Date, in samples: [Self], maximumGap: TimeInterval, tolerance: TimeInterval) -> Self? {
        var lower = 0
        var upper = samples.count
        while lower < upper {
            let mid = (lower + upper) / 2
            if samples[mid].date < date { lower = mid + 1 } else { upper = mid }
        }
        let before = lower > 0 ? samples[lower - 1] : nil
        let after = lower < samples.count ? samples[lower] : nil
        let left = before.map { date.timeIntervalSince($0.date) } ?? .infinity
        let right = after.map { $0.date.timeIntervalSince(date) } ?? .infinity
        guard left + right <= maximumGap || min(left, right) <= tolerance else { return nil }
        return left <= right ? before : after
    }
}

struct BatteryHistory: Codable {
    private(set) var samples: [BatterySample] = []
    var imported = false
    static let week: TimeInterval = 7 * 86400
    static func needsShutdown(uptime: Int?) -> Bool {
        (uptime ?? 0) >= 14 * 86400
    }

    mutating func validate(now: Date) {
        let cutoff = now.addingTimeInterval(-Self.week)
        samples = samples.filter {
            $0.date >= cutoff && $0.date <= now && (0...100).contains($0.level)
        }.sorted { $0.date < $1.date }
        if samples.isEmpty { imported = false }
    }

    /// Show the change between two measured levels, even while the stricter
    /// uninterrupted-drain monitor is waiting for enough samples.
    func recentChange(level: Int, now: Date) -> String? {
        guard let start = samples.first(where: { $0.date >= now.addingTimeInterval(-3600) }),
              now.timeIntervalSince(start.date) >= 300 else { return nil }
        let minutes = Int((now.timeIntervalSince(start.date) / 60).rounded())
        return "\(start.level)% → \(level)% in \(minutes) min"
    }

    mutating func record(_ point: BatterySample) {
        samples.removeAll { $0.date < point.date.addingTimeInterval(-Self.week) || $0.date >= point.date }
        samples.append(point)
    }

    mutating func backfill(_ log: [BatterySample]) {
        let first = samples.first?.date ?? .distantFuture
        samples.insert(contentsOf: log.filter { $0.date < first }, at: 0)
        imported = true
    }

    struct Drain: Equatable {
        let drop: Int
        let minutes: Int
        let usualDrop: Int?
        var unusual: Bool {
            // Require a meaningful absolute change too, especially when the baseline is near zero.
            if let usualDrop { return drop >= max(6, usualDrop * 2, usualDrop + 4) }
            return drop * 60 >= 30 * minutes
        }
    }

    /// Compare continuous battery-only windows of approximately half an hour.
    var drain: Drain? {
        var end = samples.count - 1
        var drops: [Double] = []
        var recent: (Int, Int)?
        while end > 0 {
            let last = samples[end]
            guard let session = last.session else { break }
            if last.pluggedIn {
                if recent == nil { return nil }
                end -= 1
                continue
            }
            var start = end
            while start > 0 {
                let previous = samples[start - 1]
                guard previous.session == session, !previous.pluggedIn,
                      samples[start].date.timeIntervalSince(previous.date) <= 420,
                      previous.level >= samples[start].level else { break }
                start -= 1
                let seconds = last.date.timeIntervalSince(previous.date)
                if seconds >= 1800 {
                    let drop = previous.level - last.level
                    let minutes = Int((seconds / 60).rounded())
                    if recent == nil { recent = (drop, minutes) }
                    else { drops.append(Double(drop) * 60 / seconds) }
                    break
                }
            }
            guard recent != nil else { return nil }
            end = start == end ? end - 1 : start
        }
        guard let (drop, minutes) = recent else { return nil }
        let usual = drops.count >= 4 ? Int((drops.sorted()[drops.count / 2] * Double(minutes)).rounded()) : nil
        return Drain(drop: drop, minutes: minutes, usualDrop: usual)
    }
}

enum BatteryLog {
    // pmset reports sporadic snapshots, including sleep and wake. Keep only
    // timestamp, power source and charge level, at most one point per 5 minutes.
    static func load(since cutoff: Date) -> [BatterySample]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "log"]
        process.qualityOfService = .utility
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        var parser = Parser()
        let reader = pipe.fileHandleForReading
        var buffer = Data()
        while let chunk = try? reader.read(upToCount: 65536), !chunk.isEmpty {
            buffer.append(chunk)
            if let end = buffer.lastIndex(of: 10) {
                parser.consume(String(decoding: buffer[...end], as: UTF8.self), since: cutoff)
                buffer.removeSubrange(...end)
            }
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return parser.buckets.values.sorted { $0.date < $1.date }
    }

    struct Parser {
        private let pattern = try! NSRegularExpression(
            pattern: #"(?m)^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4})[^\n]*?Using (Batt|AC)\s*\(Charge:\s*(\d{1,3})%?\)"#
        )
        private let formatter: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
            return f
        }()
        private(set) var buckets: [Int: BatterySample] = [:]

        mutating func consume(_ block: String, since cutoff: Date) {
            guard block.contains("Charge:") else { return }
            let text = block as NSString
            for match in pattern.matches(in: block, range: NSRange(location: 0, length: text.length)) {
                guard let date = formatter.date(from: text.substring(with: match.range(at: 1))), date >= cutoff,
                      let level = Int(text.substring(with: match.range(at: 3))), level <= 100 else { continue }
                let ac = text.substring(with: match.range(at: 2)) == "AC"
                buckets[Int(date.timeIntervalSince1970 / 300)] = BatterySample(date: date, level: level, pluggedIn: ac, session: nil)
            }
        }
    }
}
