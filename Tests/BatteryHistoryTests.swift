// swiftc -parse-as-library Sources/Notchus/Services/BatteryHistory.swift Tests/BatteryHistoryTests.swift -o /tmp/battery-tests && /tmp/battery-tests
import Foundation

@main
struct BatteryHistoryTests {
    static func main() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func point(_ minute: Int, _ level: Int, ac: Bool = false, session: Int = 0) -> BatterySample {
            BatterySample(date: start.addingTimeInterval(Double(minute * 60)), level: level, pluggedIn: ac,
                          session: start.addingTimeInterval(Double(session)))
        }

        precondition(!BatteryHistory.needsShutdown(uptime: nil))
        precondition(!BatteryHistory.needsShutdown(uptime: 14 * 86400 - 1))
        precondition(BatteryHistory.needsShutdown(uptime: 14 * 86400))
        let sparse = [point(0, 81), point(30, 74), point(98, 60)]
        func hovered(_ minute: Int) -> Int? {
            BatterySample.nearest(to: point(minute, 0).date, in: sparse, maximumGap: 2700, tolerance: 60)?.level
        }
        precondition(hovered(12) == 81 && hovered(18) == 74)
        precondition(hovered(-3) == nil && hovered(54) == nil && hovered(101) == nil)
        precondition(hovered(98) == 60)
        var restored = BatteryHistory()
        restored.backfill([point(15, 83), point(0, 90), point(5, 101), point(90, 70)])
        restored.validate(now: point(30, 80).date)
        precondition(restored.samples.map(\.level) == [90, 83])
        precondition(restored.recentChange(level: 80, now: point(30, 80).date) == "90% → 80% in 30 min")
        precondition(restored.recentChange(level: 80, now: point(90, 80).date) == nil)
        restored.validate(now: point(8 * 1440, 80).date)
        precondition(restored.samples.isEmpty && !restored.imported)
        var h = BatteryHistory()
        for i in 0...5 { h.record(point(i * 5, 90 - 3 * i)) }
        precondition(h.drain == nil)
        h.record(point(30, 75))
        precondition(h.drain == .init(drop: 15, minutes: 30, usualDrop: nil))
        precondition(h.drain?.unusual == true)
        h.record(point(35, 74, ac: true))
        precondition(h.drain == nil)
        h.record(point(40, 73))
        precondition(h.drain == nil)

        var baseline = BatteryHistory()
        for i in 0...24 { baseline.record(point(i * 5, 100 - i / 2)) }
        precondition(baseline.drain?.unusual == false)
        for i in 1...6 { baseline.record(point(120 + i * 5, 88 - 2 * i)) }
        precondition(baseline.drain == .init(drop: 12, minutes: 30, usualDrop: 3))
        precondition(baseline.drain?.unusual == true)
        let encoded = try PropertyListEncoder().encode(baseline)
        let decoded = try PropertyListDecoder().decode(BatteryHistory.self, from: encoded)
        precondition(decoded.drain == baseline.drain)
        for boundary in [point(155, 70, session: 1), point(200, 40), point(155, 80), point(155, 76, ac: true)] {
            var split = baseline
            split.record(boundary)
            precondition(split.drain == nil)
        }
        baseline.record(point(8 * 1440, 20))
        precondition(baseline.samples.count == 1)

        var parser = BatteryLog.Parser()
        parser.consume("""
        2026-12-20 19:08:01 +0530 Sleep Using Batt(Charge: 39)
        2026-12-20 19:08:49 +0530 Wake Using Batt (Charge:35%) 987 secs
        2026-12-20 19:10:49 +0530 Wake Using Batt (Charge:999%)
        2026-12-20 19:18:49 +0530 Wake Using AC (Charge:40%) 100 secs
        """, since: .distantPast)
        let imported = parser.buckets.values.sorted { $0.date < $1.date }
        precondition(imported.map(\.level) == [35, 40])
        precondition(imported.map(\.pluggedIn) == [false, true])
        var backfilled = BatteryHistory()
        backfilled.backfill(imported)
        precondition(backfilled.drain == nil && backfilled.imported)
        print("Battery history, drain, uptime and power log checks passed")
    }
}
