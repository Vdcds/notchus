import Foundation

struct StopwatchLap: Identifiable, Equatable {
    let id: UUID
    let number: Int
    let splitDuration: TimeInterval
    let totalDuration: TimeInterval
}

enum ClockSubMode: String, CaseIterable {
    case timer = "Timer"
    case stopwatch = "Stopwatch"
}

@MainActor
@Observable
final class TimerStopwatchService {
    var subMode: ClockSubMode = .timer

    // MARK: - Countdown Timer State
    var timerTotalDuration: TimeInterval = 5 * 60
    var timerRemaining: TimeInterval = 5 * 60
    var isTimerRunning: Bool = false
    var timerEndDate: Date? = nil
    var timerLabel: String = "Focus Timer"

    // MARK: - Stopwatch State
    var stopwatchElapsed: TimeInterval = 0
    var isStopwatchRunning: Bool = false
    var laps: [StopwatchLap] = []

    @ObservationIgnored var onTimerFinished: ((String, TimeInterval) -> Void)?

    @ObservationIgnored private var stopwatchAccumulated: TimeInterval = 0
    @ObservationIgnored private var stopwatchStartDate: Date? = nil
    @ObservationIgnored private var lastLapTotal: TimeInterval = 0
    @ObservationIgnored private var tickTimer: Timer?

    init() {
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
    }

    private func tick() {
        let now = Date()

        if isTimerRunning, let end = timerEndDate {
            let rem = end.timeIntervalSince(now)
            if rem <= 0 {
                timerRemaining = 0
                isTimerRunning = false
                timerEndDate = nil
                onTimerFinished?(timerLabel, timerTotalDuration)
            } else {
                timerRemaining = rem
            }
        }

        if isStopwatchRunning, let start = stopwatchStartDate {
            stopwatchElapsed = stopwatchAccumulated + now.timeIntervalSince(start)
        }
    }

    // MARK: - Timer Controls

    var timerProgress: Double {
        guard timerTotalDuration > 0 else { return 0 }
        return max(0, min(1, timerRemaining / timerTotalDuration))
    }

    func setTimerPreset(minutes: Int, label: String? = nil) {
        let secs = TimeInterval(max(10, minutes * 60))
        isTimerRunning = false
        timerEndDate = nil
        timerTotalDuration = secs
        timerRemaining = secs
        if let label {
            timerLabel = label
        } else {
            timerLabel = minutes == 25 ? "Pomodoro" : "\(minutes)m Timer"
        }
    }

    func adjustTimer(bySeconds delta: TimeInterval) {
        if isTimerRunning, let end = timerEndDate {
            let nextRem = max(5, end.timeIntervalSinceNow + delta)
            timerEndDate = Date().addingTimeInterval(nextRem)
            timerRemaining = nextRem
            timerTotalDuration = max(timerTotalDuration, nextRem)
        } else {
            let next = max(15, min(6 * 3600, timerRemaining + delta))
            timerRemaining = next
            timerTotalDuration = next
        }
    }

    func toggleTimer() {
        if isTimerRunning {
            if let end = timerEndDate {
                timerRemaining = max(0, end.timeIntervalSinceNow)
            }
            isTimerRunning = false
            timerEndDate = nil
        } else {
            if timerRemaining <= 0.5 {
                timerRemaining = timerTotalDuration
            }
            timerEndDate = Date().addingTimeInterval(timerRemaining)
            isTimerRunning = true
        }
    }

    func resetTimer() {
        isTimerRunning = false
        timerEndDate = nil
        timerRemaining = timerTotalDuration
    }

    func snoozeTimerOneMinute() {
        timerTotalDuration = 60
        timerRemaining = 60
        timerEndDate = Date().addingTimeInterval(60)
        isTimerRunning = true
    }

    // MARK: - Stopwatch Controls

    func toggleStopwatch() {
        if isStopwatchRunning {
            if let start = stopwatchStartDate {
                stopwatchAccumulated += Date().timeIntervalSince(start)
                stopwatchElapsed = stopwatchAccumulated
            }
            stopwatchStartDate = nil
            isStopwatchRunning = false
        } else {
            stopwatchStartDate = Date()
            isStopwatchRunning = true
        }
    }

    func recordLap() {
        guard isStopwatchRunning || stopwatchElapsed > 0 else { return }
        let total = stopwatchElapsed
        let split = max(0, total - lastLapTotal)
        lastLapTotal = total
        let lap = StopwatchLap(
            id: UUID(),
            number: laps.count + 1,
            splitDuration: split,
            totalDuration: total
        )
        laps.insert(lap, at: 0)
    }

    func resetStopwatch() {
        isStopwatchRunning = false
        stopwatchStartDate = nil
        stopwatchAccumulated = 0
        stopwatchElapsed = 0
        lastLapTotal = 0
        laps.removeAll()
    }

    var fastestLapID: UUID? {
        guard laps.count >= 2 else { return nil }
        return laps.min(by: { $0.splitDuration < $1.splitDuration })?.id
    }

    var slowestLapID: UUID? {
        guard laps.count >= 2 else { return nil }
        return laps.max(by: { $0.splitDuration < $1.splitDuration })?.id
    }

    // MARK: - Formatting

    var hasActiveClockForWings: Bool {
        isTimerRunning || isStopwatchRunning
    }

    var compactWingText: String {
        if isTimerRunning {
            return Self.formatCompact(timerRemaining)
        }
        if isStopwatchRunning {
            return Self.formatCompact(stopwatchElapsed)
        }
        return ""
    }

    static func formatCompact(_ interval: TimeInterval) -> String {
        let total = max(0, Int(ceil(interval)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    static func formatChronograph(_ interval: TimeInterval) -> (main: String, centis: String) {
        let clamped = max(0, interval)
        let totalSecs = Int(clamped)
        let centis = Int((clamped - Double(totalSecs)) * 100) % 100
        let h = totalSecs / 3600
        let m = (totalSecs % 3600) / 60
        let s = totalSecs % 60
        let main = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
        return (main, String(format: ".%02d", centis))
    }
}
