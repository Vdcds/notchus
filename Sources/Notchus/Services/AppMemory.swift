import Darwin
import Foundation

struct AppMemory: Identifiable {
    let id: String
    let name: String
    let bytes: UInt64

    /// Group embedded helpers (including Chromium renderers) at the outer .app.
    static func bundlePath(_ executable: String) -> String? {
        guard let suffix = executable.range(of: ".app/", options: .caseInsensitive) else { return nil }
        return String(executable[..<executable.index(before: suffix.upperBound)])
    }

    static func snapshot() -> [Self] {
        let estimate = proc_listallpids(nil, 0)
        var pids = [pid_t](repeating: 0, count: max(1024, Int(estimate) + 128))
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard count > 0 else { return [] }
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        var totals = [String: UInt64]()
        for pid in pids.prefix(Int(count)) where pid > 0 {
            guard proc_pidpath(pid, &path, UInt32(path.count)) > 0,
                  let bundle = bundlePath(String(cString: path)) else { continue }
            var usage = rusage_info_v2()
            let result = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
            }
            guard result == 0, usage.ri_phys_footprint > 0 else { continue }
            totals[bundle, default: 0] += usage.ri_phys_footprint
        }
        return totals.map { path, bytes in
            Self(id: path, name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent, bytes: bytes)
        }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
    }

    /// Divide the grid proportionally and award leftover cells to the largest
    /// fractional remainders. Tiny apps keep their exact value in the list.
    static func cells(_ apps: [Self], count: Int) -> [Int] {
        let total = apps.reduce(0.0) { $0 + Double($1.bytes) }
        guard count > 0, total > 0 else { return [] }
        let shares = apps.map { Double($0.bytes) / total * Double(count) }
        var sizes = shares.map(Int.init)
        let fractions = shares.map { $0 - floor($0) }
        let order = fractions.indices.sorted { fractions[$0] > fractions[$1] }
        for i in order.prefix(count - sizes.reduce(0, +)) { sizes[i] += 1 }
        return sizes.indices.flatMap { Array(repeating: $0, count: sizes[$0]) }
    }
}
