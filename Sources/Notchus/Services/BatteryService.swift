import AppKit
import IOKit.ps
import Observation

struct BatteryReading: Equatable {
    let level: Int
    let pluggedIn: Bool
    let charging: Bool
    let minutes: Int?

    static func current() -> BatteryReading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [AnyObject] else { return nil }
        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  desc[kIOPSIsPresentKey] as? Bool != false,
                  let state = desc[kIOPSPowerSourceStateKey] as? String,
                  state == kIOPSACPowerValue || state == kIOPSBatteryPowerValue,
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0, (0...max).contains(current) else { continue }
            let plugged = state == kIOPSACPowerValue
            let charging = plugged && desc[kIOPSIsChargingKey] as? Bool == true
            let time = desc[plugged ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            let minutes = time.flatMap { (1..<65535).contains($0) && (!plugged || charging) ? $0 : nil }
            return BatteryReading(level: Int((100 * Double(current) / Double(max)).rounded()),
                                  pluggedIn: plugged, charging: charging, minutes: minutes)
        }
        return nil
    }

    var symbol: String {
        if charging { return "battery.100.bolt" }
        return "battery.\(min(100, ((level + 12) / 25) * 25))percent"
    }

    var status: String {
        if charging { return "Charging" }
        if pluggedIn { return level == 100 ? "Fully charged" : "Power adapter" }
        return "On battery"
    }
}

@MainActor @Observable
final class BatteryService {
    private(set) var reading: BatteryReading?
    private(set) var history: BatteryHistory
    private(set) var uptime: Int?
    private(set) var drain: BatteryHistory.Drain?
    private(set) var importing = false
    var needsShutdown: Bool { BatteryHistory.needsShutdown(uptime: uptime) }
    var hasWarning: Bool { needsShutdown || drain?.unusual == true }

    @ObservationIgnored private var nextImport = Date.distantPast
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var session = Date()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var wake: NSObjectProtocol?
    @ObservationIgnored private var powerSource: CFRunLoopSource?
    private let file = URL.applicationSupportDirectory.appending(path: "Notchus/battery.plist")
    private let writer = DispatchQueue(label: "dev.betterdev.notchus.battery", qos: .utility)

    init() {
        history = (try? PropertyListDecoder().decode(BatteryHistory.self, from: Data(contentsOf: file))) ?? BatteryHistory()
        history.validate(now: Date())
        refresh()
        let timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 5
        self.timer = timer
        wake = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                                 object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.session = Date()
                self?.refresh()
            }
        }
        powerSource = IOPSNotificationCreateRunLoopSource({ ptr in
            guard let ptr else { return }
            let service = Unmanaged<BatteryService>.fromOpaque(ptr).takeUnretainedValue()
            MainActor.assumeIsolated { service.refresh() }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }
    }

    deinit {
        retry?.cancel()
        timer?.invalidate()
        if let wake { NSWorkspace.shared.notificationCenter.removeObserver(wake) }
        if let powerSource { CFRunLoopSourceInvalidate(powerSource) }
    }

    func refresh(allowRetry: Bool = true) {
        let now = Date()
        var boot = timeval()
        var size = MemoryLayout.size(ofValue: boot)
        if sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 {
            uptime = max(0, Int(now.timeIntervalSince1970) - boot.tv_sec)
        }
        reading = BatteryReading.current()
        guard let reading else {
            drain = nil
            session = now
            // The battery may briefly disappear while the power source changes or the Mac wakes.
            if allowRetry, retry == nil, !history.samples.isEmpty {
                retry = Task { [weak self] in
                    defer { self?.retry = nil }
                    for delay in [2, 5, 10] {
                        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                        guard let self, self.reading == nil else { return }
                        self.refresh(allowRetry: false)
                    }
                }
            }
            return
        }
        let last = history.samples.last
        if last?.pluggedIn != reading.pluggedIn { session = now }
        if let last, last.session == session, (0..<295).contains(now.timeIntervalSince(last.date)) { return }
        history.record(BatterySample(date: now, level: reading.level, pluggedIn: reading.pluggedIn, session: session))
        drain = history.drain
        save()
    }

    func openTab() {
        refresh()
        guard reading != nil, !history.imported, !importing, Date() >= nextImport else { return }
        nextImport = Date().addingTimeInterval(900)
        importing = true
        Task {
            let cutoff = Date().addingTimeInterval(-BatteryHistory.week)
            let log = await Task.detached(priority: .utility) { BatteryLog.load(since: cutoff) }.value
            if let log, !log.isEmpty {
                history.backfill(log)
                history.validate(now: Date())
                save()
            }
            importing = false
        }
    }

    private func save() {
        writer.async { [history, file] in
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try PropertyListEncoder().encode(history).write(to: file, options: .atomic)
            } catch {
                NSLog("Notchus could not save battery history: %@", error.localizedDescription)
            }
        }
    }
}
