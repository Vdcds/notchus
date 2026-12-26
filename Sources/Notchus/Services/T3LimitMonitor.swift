import Foundation

struct T3LowLimit: Equatable, Identifiable {
    let provider: String
    let window: T3UsageWindow

    var id: String { window.id }
    var remainingText: String {
        let left = window.remainingPercent
        if left > 0 && left < 1 { return "<1%" }
        return "\(Int(left))%"
    }

    var summary: String { "\(provider) · \(window.label) · \(remainingText) left" }
}

/// Window IDs from the cache reader include the provider filename.
struct T3LimitMonitor {
    private let defaults: UserDefaults
    private static let key = "Notchus.notifiedLowWindows"
    private var notifiedUntil: [String: Date]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        notifiedUntil = defaults.dictionary(forKey: Self.key) as? [String: Date] ?? [:]
    }

    mutating func update(_ providers: [T3ProviderLimit], now: Date = Date())
        -> (low: [T3LowLimit], newlyLow: [T3LowLimit]) {
        // A cache can briefly disappear during a write. Only a valid reading or
        // the end of the window should rearm its alert.
        var notified = notifiedUntil.filter { $0.value > now }
        var low: [T3LowLimit] = []
        var newlyLow: [T3LowLimit] = []
        for provider in providers where !provider.needsUsageAccess {
            for window in provider.windows {
                let expiry = window.resetsAt ?? .distantFuture
                guard expiry > now else { continue }
                guard window.remainingPercent < 20 else {
                    notified[window.id] = nil
                    continue
                }
                let warning = T3LowLimit(provider: provider.displayName, window: window)
                low.append(warning)
                if notified[window.id] == nil { newlyLow.append(warning) }
                notified[window.id] = expiry
            }
        }
        if notifiedUntil != notified {
            notifiedUntil = notified
            defaults.set(notified, forKey: Self.key)
        }
        low.sort { $0.window.remainingPercent < $1.window.remainingPercent }
        return (low, newlyLow)
    }
}
