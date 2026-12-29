import Foundation
import Observation

struct Capacity: Codable, Equatable {
    let used: UInt64
    let total: UInt64

    init?(used: UInt64, total: UInt64) {
        guard total > 0, used <= total else { return nil }
        self.used = used
        self.total = total
    }

    var percent: Double { 100 * Double(used) / Double(total) }

    static func memory() -> Capacity? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats) / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        // Estimate resident use without counting file-backed caches or purgeable pages.
        let anonymous = max(0, Int(stats.internal_page_count) - Int(stats.purgeable_count))
        let pages = UInt64(anonymous) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let total = ProcessInfo.processInfo.physicalMemory
        return Capacity(used: min(pages * UInt64(vm_kernel_page_size), total), total: total)
    }

    static func storage() -> Capacity? {
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        guard let values = try? root.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
              let total = values.volumeTotalCapacity, total > 0,
              let free = values.volumeAvailableCapacity, (0...total).contains(free) else { return nil }
        return Capacity(used: UInt64(total - free), total: UInt64(total))
    }
}

struct SystemSample: Codable {
    let date: Date
    let memory: Capacity?
    let storage: Capacity?

    static func current() -> Self {
        SystemSample(date: Date(), memory: .memory(), storage: .storage())
    }
}

struct SystemHistory: Codable {
    private(set) var samples: [SystemSample] = []

    mutating func record(_ point: SystemSample) {
        samples.removeAll { $0.date < point.date.addingTimeInterval(-BatteryHistory.week) || $0.date >= point.date }
        samples.append(point)
    }
}

@MainActor @Observable
final class SystemUsage {
    private(set) var current: SystemSample?
    private(set) var history: SystemHistory
    private let file = URL.applicationSupportDirectory.appending(path: "Notchus/system.plist")
    private let writer = DispatchQueue(label: "dev.betterdev.notchus.system", qos: .utility)
    @ObservationIgnored private var sampling: Task<Void, Never>?

    // Keep color assignments stable through reordering and tab switches.
    // No app identifiers are written to disk.
    @ObservationIgnored private var colorSlots: [String: Int] = [:]

    func colorSlot(for app: String) -> Int {
        if let slot = colorSlots[app] { return slot }
        let slot = colorSlots.count
        colorSlots[app] = slot
        return slot
    }

    init() {
        history = (try? PropertyListDecoder().decode(SystemHistory.self, from: Data(contentsOf: file))) ?? SystemHistory()
        sampling = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(300), tolerance: .seconds(10))
            }
        }
    }

    deinit { sampling?.cancel() }

    func refresh() async {
        let point = await Task.detached(priority: .utility) { SystemSample.current() }.value
        if let current, current.date > point.date { return }
        current = point
        guard point.memory != nil || point.storage != nil else { return }
        if let last = history.samples.last, (0..<290).contains(point.date.timeIntervalSince(last.date)),
           Calendar.current.isDate(last.date, equalTo: point.date, toGranularity: .hour) { return }
        history.record(point)
        writer.async { [history, file] in
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try PropertyListEncoder().encode(history).write(to: file, options: .atomic)
            } catch {
                NSLog("Notchus could not save system history: %@", error.localizedDescription)
            }
        }
    }
}
