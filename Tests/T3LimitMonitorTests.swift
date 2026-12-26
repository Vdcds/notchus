// Standalone checks for Command Line Tools installations without XCTest.
// swiftc -parse-as-library Sources/Notchus/Services/{T3CodeService,T3LimitMonitor}.swift Tests/T3LimitMonitorTests.swift -lsqlite3 -o /tmp/limit-tests && /tmp/limit-tests
import Foundation

@main
struct T3LimitMonitorTests {
    static func main() {
        let suite = "Notchus.Tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = now.addingTimeInterval(3600)
        func provider(_ name: String, _ used: [Double], until: Date? = nil, blocked: Bool = false) -> T3ProviderLimit {
            let windows = used.enumerated().map { index, pct in
                T3UsageWindow(id: "\(name)-\(index)", kind: index == 0 ? "session" : "weekly",
                              label: "Window \(index)", usedPercent: pct, resetsAt: until, windowDurationMins: nil)
            }
            return T3ProviderLimit(id: name, displayName: name, status: "ready", checkedAt: now,
                                   windows: windows, needsUsageAccess: blocked)
        }
        var monitor = T3LimitMonitor(defaults: defaults)
        let boundary = provider("A", [79.9, 80, 80.01], until: reset)
        let first = monitor.update([boundary], now: now)
        precondition(first.newlyLow.map(\.id) == ["A-2"])
        precondition(first.low[0].remainingText == "19%")
        precondition(monitor.update([], now: now).newlyLow.isEmpty)
        precondition(monitor.update([boundary], now: now).newlyLow.isEmpty)
        monitor = T3LimitMonitor(defaults: defaults)
        let b = provider("B", [100, 99.4])
        let simultaneous = monitor.update([boundary, b], now: now)
        precondition(simultaneous.newlyLow.map(\.id) == ["B-0", "B-1"])
        precondition(simultaneous.low.map(\.remainingText) == ["0%", "<1%", "19%"])
        precondition(monitor.update([provider("B", [80, 99])], now: now).newlyLow.isEmpty)
        precondition(monitor.update([b], now: now).newlyLow.map(\.id) == ["B-0"])
        precondition(monitor.update([boundary], now: reset).low.isEmpty)
        precondition(monitor.update([provider("A", [0, 0, 92], until: reset.addingTimeInterval(3600))],
                                    now: reset).newlyLow.map(\.id) == ["A-2"])
        precondition(monitor.update([provider("C", [99], blocked: true)], now: now).low.isEmpty)
        print("Limit checks passed")
    }
}
