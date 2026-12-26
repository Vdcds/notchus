import AppKit
import CoreGraphics
import Foundation

struct ManagedDisplay: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let isBuiltIn: Bool
    let isMain: Bool
    let width: Int
    let height: Int
    let refreshRate: Int
    var brightness: Float // 0.0 ... 1.0
    let supportsHardwareBrightness: Bool

    var resolutionText: String {
        refreshRate > 0 ? "\(width)×\(height) · \(refreshRate)Hz" : "\(width)×\(height)"
    }
}

@MainActor
@Observable
final class DisplayService {
    var displays: [ManagedDisplay] = []
    var nightShiftEnabled: Bool = false
    var nightShiftSupported: Bool = false

    private var dsHandle: UnsafeMutableRawPointer?
    private var getBrightnessFn: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32)?
    private var setBrightnessFn: (@convention(c) (CGDirectDisplayID, Float) -> Int32)?

    private var cbHandle: UnsafeMutableRawPointer?
    private var blueLightClient: NSObject?
    private var pollTimer: Timer?
    private var screenObserver: NSObjectProtocol?

    init() {
        loadDisplayServices()
        loadCoreBrightness()
        refresh()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshBrightnessValues()
            }
        }
    }

    private func loadDisplayServices() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY) else {
            return
        }
        dsHandle = handle
        if let sym = dlsym(handle, "DisplayServicesGetBrightness") {
            getBrightnessFn = unsafeBitCast(sym, to: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
        }
        if let sym = dlsym(handle, "DisplayServicesSetBrightness") {
            setBrightnessFn = unsafeBitCast(sym, to: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)
        }
    }

    private func loadCoreBrightness() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) else {
            return
        }
        cbHandle = handle
        if let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type {
            let client = cls.init()
            let supportsSel = NSSelectorFromString("supportsBlueLightReduction")
            if cls.responds(to: supportsSel) {
                blueLightClient = client
                nightShiftSupported = true
                refreshNightShiftStatus()
            }
        }
    }

    func refresh() {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            displays = []
            return
        }

        var ids = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &ids, &displayCount) == .success else {
            displays = []
            return
        }

        var screenByID: [CGDirectDisplayID: NSScreen] = [:]
        for screen in NSScreen.screens {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                screenByID[CGDirectDisplayID(num.uint32Value)] = screen
            }
        }

        var result: [ManagedDisplay] = []
        for id in ids {
            let screen = screenByID[id]
            let isBuiltIn = CGDisplayIsBuiltin(id) != 0
            let isMain = CGDisplayIsMain(id) != 0
            let mode = CGDisplayCopyDisplayMode(id)
            let width = mode?.width ?? Int(CGDisplayPixelsWide(id))
            let height = mode?.height ?? Int(CGDisplayPixelsHigh(id))
            let refresh = Int((mode?.refreshRate ?? 0).rounded())

            var b: Float = 0.5
            var supportsHW = false
            if let getB = getBrightnessFn, getB(id, &b) == 0 {
                supportsHW = true
            }

            let name = screen?.localizedName ?? (isBuiltIn ? "Built-in Display" : "External Display")
            result.append(
                ManagedDisplay(
                    id: id,
                    name: name,
                    isBuiltIn: isBuiltIn,
                    isMain: isMain,
                    width: width,
                    height: height,
                    refreshRate: refresh,
                    brightness: max(0, min(1, b)),
                    supportsHardwareBrightness: supportsHW
                )
            )
        }

        // Built-in display first, then external monitors
        displays = result.sorted { a, b in
            if a.isBuiltIn != b.isBuiltIn { return a.isBuiltIn }
            return a.isMain && !b.isMain
        }
    }

    func refreshBrightnessValues() {
        guard let getB = getBrightnessFn else { return }
        for idx in displays.indices {
            if displays[idx].supportsHardwareBrightness {
                var b: Float = displays[idx].brightness
                if getB(displays[idx].id, &b) == 0 {
                    displays[idx].brightness = max(0, min(1, b))
                }
            }
        }
    }

    func setBrightness(_ value: Float, for displayID: CGDirectDisplayID) {
        let clamped = max(0.02, min(1.0, value))
        if let idx = displays.firstIndex(where: { $0.id == displayID }) {
            displays[idx].brightness = clamped
        }
        if let setB = setBrightnessFn {
            _ = setB(displayID, clamped)
        }
    }

    func setPrimaryBrightness(_ value: Float) {
        if let primary = displays.first(where: { $0.supportsHardwareBrightness }) {
            setBrightness(value, for: primary.id)
        }
    }

    var primaryDisplay: ManagedDisplay? {
        displays.first(where: { $0.supportsHardwareBrightness }) ?? displays.first
    }

    func toggleNightShift() {
        guard let client = blueLightClient else { return }
        let next = !nightShiftEnabled
        let sel = NSSelectorFromString("setEnabled:")
        if client.responds(to: sel) {
            typealias SetEnabledIMP = @convention(c) (AnyObject, Selector, Bool) -> Bool
            if let imp = class_getMethodImplementation(type(of: client), sel) {
                let fn = unsafeBitCast(imp, to: SetEnabledIMP.self)
                if fn(client, sel, next) {
                    nightShiftEnabled = next
                }
            }
        }
    }

    private func refreshNightShiftStatus() {
        // CBBlueLightClient status struct is private; start false and track toggles safely
        nightShiftEnabled = false
    }

    func openDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
