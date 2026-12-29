// swiftc -parse-as-library Sources/Notchus/Services/{SystemUsage,BatteryHistory,AppMemory}.swift Tests/SystemUsageTests.swift -o /tmp/system-tests && /tmp/system-tests
import Foundation

@main
struct SystemUsageTests {
    static func main() throws {
        precondition(Capacity(used: 1, total: 0) == nil)
        precondition(Capacity(used: 3, total: 2) == nil)
        let memory = Capacity(used: 12, total: 16)!
        precondition(memory.percent == 75)

        let now = Date()
        let parent = "/Applications/Editor.app"
        let helper = parent + "/Contents/Frameworks/Renderer.app/Contents/MacOS/Renderer"
        precondition(AppMemory.bundlePath(helper) == parent)
        precondition(AppMemory.bundlePath(parent + "/Contents/MacOS/Editor") == parent)
        precondition(AppMemory.bundlePath("/usr/bin/head") == nil)
        let apps = [67, 32, 1].enumerated().map {
            AppMemory(id: String($0.offset), name: "App", bytes: UInt64($0.element))
        }
        precondition(AppMemory.cells([], count: 160).isEmpty)
        precondition(AppMemory.cells(apps, count: 0).isEmpty)
        for n in 1...200 {
            let owners = AppMemory.cells(apps, count: n)
            precondition(owners.count == n && owners == owners.sorted())
            for (i, app) in apps.enumerated() {
                let expected = Double(n) * Double(app.bytes) / 100
                precondition(abs(Double(owners.filter { $0 == i }.count) - expected) < 1)
            }
        }
        var history = SystemHistory()
        history.record(.init(date: now.addingTimeInterval(-8 * 86400), memory: nil, storage: nil))
        history.record(.init(date: now, memory: memory, storage: nil))
        let encoded = try PropertyListEncoder().encode(history)
        let loaded = try PropertyListDecoder().decode(SystemHistory.self, from: encoded)
        precondition(loaded.samples.count == 1 && loaded.samples.first?.memory == memory)
        precondition(loaded.samples.first?.storage == nil)
        print("System capacity, app helpers, grid allocation and storage persistence checks passed")
    }
}
