import Foundation
import AppKit
import CoreGraphics

// sidecar-fit.swift — Keep Apple Sidecar virtual display at its native HiDPI mode
// across all layouts (Full Screen, Touch Bar, Sidebar, Sidebar+Touch Bar) and
// recover WindowServer virtual-display reconfiguration hangs (1x1 bounds / blur lock
// and 2560x1440@1x fallback on macOS 26 + NullMoth NVRM).
//
// Usage:
//   sidecar-fit [--apply | --auto | --list | --status | --watch]

private let kSidecarVendorAAPL: UInt32 = 0x6161706c // 'aapl'
private let kSidecarModelIPad:  UInt32 = 0x69506164 // 'iPad'

private let kModeOpts: CFDictionary = [
    kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue as Any
] as CFDictionary

private let kKnownIpadPixels: Set<String> = [
    // 12.9" / 13" iPad Pro (full, Touch Bar, Sidebar, Sidebar+Touch Bar)
    "2732x2048", "2732x1892", "2604x2048", "2576x2048", "2576x1892",
    "2752x2064", "2752x1908", "2624x2064", "2596x2064", "2596x1908",
    // 11" iPad Pro / Air / Mini / 10.9" / 10.2"
    "2420x1668", "2388x1668", "2360x1640", "2266x1488",
    "2160x1620", "2048x1536"
]

private let kDateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f
}()

private func ts() -> String {
    return kDateFormatter.string(from: Date())
}

private func logLine(_ msg: String) {
    print("\(ts()) \(msg)")
    fflush(stdout)
}

private func isWatchDaemonRunning() -> Bool {
    let lockPath = "/tmp/com.dsh.sidecar-fit.watch.pid"
    guard let s = try? String(contentsOfFile: lockPath, encoding: .utf8),
          let pid = Int32(s.trimmingCharacters(in: .whitespacesAndNewlines)),
          pid > 0, pid != getpid() else {
        return false
    }
    return kill(pid, 0) == 0
}

private func onlineDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetOnlineDisplayList(0, nil, &count)
    guard count > 0 else { return [] }
    var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetOnlineDisplayList(count, &displays, &count)
    return Array(displays.prefix(Int(count)))
}

private func isSidecarDisplay(_ d: CGDirectDisplayID, modes: [CGDisplayMode]) -> Bool {
    if CGDisplayIsBuiltin(d) != 0 { return false }
    let vendor = CGDisplayVendorNumber(d)
    let model  = CGDisplayModelNumber(d)
    if vendor == kSidecarVendorAAPL && model == kSidecarModelIPad { return true }
    if vendor == 0x610 && model == 0x1008 { return true }
    if vendor == kSidecarVendorAAPL { return true }
    if modes.contains(where: { kKnownIpadPixels.contains("\($0.pixelWidth)x\($0.pixelHeight)") }) {
        return true
    }
    return false
}

private func pickTargetMode(from rawModes: [CGDisplayMode]) -> CGDisplayMode? {
    // SidecarDisplayAgent registers the active layout's exact HiDPI (2x) + LoDPI (1x) pair
    // (1366x1024@2x full, 1366x946@2x Touch Bar, 1302x1024@2x Sidebar, 1288x946@2x both).
    // Prefer the largest-area HiDPI mode that is not WindowServer's generic 2560x1440 fallback.
    let hidpiAll = rawModes.filter { $0.pixelWidth > $0.width && $0.pixelHeight > $0.height }
    let hidpiNonFallback = hidpiAll.filter { !($0.pixelWidth == 2560 && $0.pixelHeight == 1440) }
    let hidpiPool = hidpiNonFallback.isEmpty ? hidpiAll : hidpiNonFallback

    let comparator: (CGDisplayMode, CGDisplayMode) -> Bool = { a, b in
        let areaA = a.pixelWidth * a.pixelHeight
        let areaB = b.pixelWidth * b.pixelHeight
        if areaA != areaB { return areaA < areaB }
        if a.width != b.width { return a.width < b.width }
        return a.refreshRate < b.refreshRate
    }

    if let bestHiDPI = hidpiPool.max(by: comparator) {
        return bestHiDPI
    }

    let nonFallback = rawModes.filter { !($0.pixelWidth == 2560 && $0.pixelHeight == 1440) }
    let pool = nonFallback.isEmpty ? rawModes : nonFallback
    return pool.max(by: comparator)
}

private func pickAlternate1xMode(from rawModes: [CGDisplayMode], matching target: CGDisplayMode) -> CGDisplayMode? {
    return rawModes.first {
        $0.width == target.width &&
        $0.height == target.height &&
        $0.pixelWidth == $0.width
    }
}

private func applyMode(_ d: CGDirectDisplayID, mode: CGDisplayMode) -> CGError {
    var cfg: CGDisplayConfigRef?
    let brc = CGBeginDisplayConfiguration(&cfg)
    guard brc == .success, let cfgRef = cfg else { return brc }
    let mrc = CGConfigureDisplayWithDisplayMode(cfgRef, d, mode, nil)
    if mrc != .success {
        CGCancelDisplayConfiguration(cfgRef)
        return mrc
    }
    return CGCompleteDisplayConfiguration(cfgRef, .permanently)
}

private struct SidecarState {
    let display: CGDirectDisplayID
    let target: CGDisplayMode
    let current: CGDisplayMode?
    let bounds: CGRect
    let rawModes: [CGDisplayMode]
    let mirroring: Bool

    var boundsBroken: Bool {
        bounds.width < 100 || bounds.height < 100
    }

    var modeMatches: Bool {
        guard let cur = current else { return false }
        let wantHiDPI = target.pixelWidth > target.width
        let curHiDPI  = cur.pixelWidth > cur.width
        return cur.width == target.width &&
               cur.height == target.height &&
               cur.pixelWidth == target.pixelWidth &&
               cur.pixelHeight == target.pixelHeight &&
               curHiDPI == wantHiDPI
    }

    var needsFix: Bool {
        if mirroring { return false }
        return boundsBroken || !modeMatches
    }
}

private func inspectSidecarDisplays() -> [SidecarState] {
    var result: [SidecarState] = []
    for d in onlineDisplays() {
        guard let rawModes = CGDisplayCopyAllDisplayModes(d, kModeOpts) as? [CGDisplayMode],
              isSidecarDisplay(d, modes: rawModes),
              let target = pickTargetMode(from: rawModes) else { continue }
        let cur = CGDisplayCopyDisplayMode(d)
        let bounds = CGDisplayBounds(d)
        let mirror = CGDisplayIsInMirrorSet(d) != 0
        result.append(SidecarState(
            display: d,
            target: target,
            current: cur,
            bounds: bounds,
            rawModes: rawModes,
            mirroring: mirror
        ))
    }
    return result
}

private func fixSidecarState(_ st: SidecarState, verbose: Bool) -> Bool {
    let d = st.display
    let cw = st.current?.width ?? 0
    let ch = st.current?.height ?? 0
    let cpw = st.current?.pixelWidth ?? 0
    let cph = st.current?.pixelHeight ?? 0

    // If CoreGraphics reports the mode already matches target while bounds are stuck at 1x1,
    // bounce briefly through the 1x mode first so WindowServer cannot elide the reconfiguration.
    if st.modeMatches && st.boundsBroken,
       let alt1x = pickAlternate1xMode(from: st.rawModes, matching: st.target) {
        _ = applyMode(d, mode: alt1x)
        usleep(120_000)
    }

    let rc = applyMode(d, mode: st.target)
    if rc != .success {
        fputs(String(format: "%@ FAIL: Sidecar 0x%x apply %dx%d (px %dx%d) rc=%d\n",
                     ts(), d, st.target.width, st.target.height,
                     st.target.pixelWidth, st.target.pixelHeight, rc.rawValue), stderr)
        fflush(stderr)
        return false
    }

    let newBounds = CGDisplayBounds(d)
    if verbose {
        logLine(String(
            format: "FIXED: Sidecar 0x%x %dx%d(px %dx%d, bounds %.0fx%.0f) -> %dx%d HiDPI (px %dx%d, bounds %.0fx%.0f)",
            d, cw, ch, cpw, cph, st.bounds.width, st.bounds.height,
            st.target.width, st.target.height, st.target.pixelWidth, st.target.pixelHeight,
            newBounds.width, newBounds.height
        ))
    }
    return true
}

private func runList() {
    for d in onlineDisplays() {
        let rawModes = (CGDisplayCopyAllDisplayModes(d, kModeOpts) as? [CGDisplayMode]) ?? []
        let sidecar = isSidecarDisplay(d, modes: rawModes)
        let cur = CGDisplayCopyDisplayMode(d)
        let bounds = CGDisplayBounds(d)
        let cw = cur?.width ?? 0
        let ch = cur?.height ?? 0
        let cpw = cur?.pixelWidth ?? 0
        let cph = cur?.pixelHeight ?? 0
        let mirror = CGDisplayIsInMirrorSet(d) != 0
        let tag = CGDisplayIsBuiltin(d) != 0 ? "builtin" : (sidecar ? "SIDECAR" : "external")
        print(String(
            format: "Display 0x%x [%@] vendor=0x%x model=0x%x mirror=%d bounds=%.0fx%.0f current=%dx%d (px %dx%d)",
            d, tag, CGDisplayVendorNumber(d), CGDisplayModelNumber(d),
            mirror ? 1 : 0, bounds.width, bounds.height, cw, ch, cpw, cph
        ))
        if sidecar {
            let sorted = rawModes.sorted {
                ($0.pixelWidth * $0.pixelHeight, $0.width) > ($1.pixelWidth * $1.pixelHeight, $1.width)
            }
            var seen = Set<String>()
            for m in sorted {
                let k = "\(m.width)x\(m.height)@\(m.pixelWidth)x\(m.pixelHeight)"
                if seen.insert(k).inserted {
                    let hidpi = (m.pixelWidth > m.width) ? "HiDPI" : "1x"
                    print("  mode: \(m.width)x\(m.height) \(hidpi) (px \(m.pixelWidth)x\(m.pixelHeight))")
                }
            }
        }
    }
}

private func runOneShot(quietAuto: Bool) {
    // Avoid racing with the live --watch daemon when invoked by 20s camera-caps-guard.sh
    if quietAuto && isWatchDaemonRunning() {
        return
    }
    let states = inspectSidecarDisplays()
    if states.isEmpty {
        if !quietAuto { print("No active Sidecar display found.") }
        return
    }
    for st in states {
        if st.mirroring {
            if !quietAuto {
                let cw = st.current?.width ?? 0
                let ch = st.current?.height ?? 0
                print(String(format: "Sidecar 0x%x is mirroring main display (%dx%d); skipped.", st.display, cw, ch))
            }
            continue
        }
        if !st.needsFix {
            if !quietAuto {
                let cw = st.current?.width ?? 0
                let ch = st.current?.height ?? 0
                let cpw = st.current?.pixelWidth ?? 0
                let cph = st.current?.pixelHeight ?? 0
                print(String(format: "OK: Sidecar 0x%x already native HiDPI %dx%d (px %dx%d, bounds %.0fx%.0f)",
                             st.display, cw, ch, cpw, cph, st.bounds.width, st.bounds.height))
            }
            continue
        }
        if !fixSidecarState(st, verbose: true) && !quietAuto {
            exit(1)
        }
    }
}

// MARK: - Faceless AppKit event-driven + 1s watchdog daemon (--watch)
// Running under NSApplication.shared (.prohibited = no Dock/menu bar) ensures the
// SkyLight/WindowServer Mach port is actively pumped on the main thread, so:
//   1. kCGSDisplayWillReconfigure never times out (0ms reply instead of 250ms stall)
//   2. CoreGraphics's in-process display & mode tables refresh on every layout toggle
//   3. Both didChangeScreenParametersNotification and CGDisplayReconfigurationCallback fire reliably.

private final class SidecarWatcher: NSObject, NSApplicationDelegate {
    private var pollTimer: Timer?
    private var debounceTimer: Timer?
    private var sigTermSrc: DispatchSourceSignal?
    private var sigIntSrc: DispatchSourceSignal?

    private var firstBrokenAt: [CGDirectDisplayID: TimeInterval] = [:]
    private var lastAttemptAt: [CGDirectDisplayID: TimeInterval] = [:]
    private var failCount: [CGDirectDisplayID: Int] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        let pidFile = "/tmp/com.dsh.sidecar-fit.watch.pid"
        try? "\(getpid())\n".write(toFile: pidFile, atomically: true, encoding: .utf8)

        logLine("WATCH: started (AppKit faceless, pid=\(getpid()))")

        // Signal handlers on main queue for clean exit
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { NSApplication.shared.terminate(nil) }
        term.resume()
        sigTermSrc = term
        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler { NSApplication.shared.terminate(nil) }
        intr.resume()
        sigIntSrc = intr

        // 1) AppKit screen-parameter change notification (fires after every WindowServer reconfig)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onScreenParamsChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // 2) CoreGraphics display reconfiguration callback (main thread, pumped by NSApplication)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRegisterReconfigurationCallback({ _, flags, userInfo in
            guard let userInfo = userInfo else { return }
            if !flags.contains(.beginConfigurationFlag) {
                let watcher = Unmanaged<SidecarWatcher>.fromOpaque(userInfo).takeUnretainedValue()
                watcher.scheduleDebouncedCheck(delay: 0.35, fromCallback: true)
            }
        }, ctx)

        // 3) Lightweight 1s watchdog on main RunLoop to catch silent 1x1 bounds hangs
        //    (where WindowServer aborts reconfiguration without posting CGXDisplaysDidReconfigure)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkNow(fromCallback: false)
        }
        pollTimer?.tolerance = 0.2

        checkNow(fromCallback: false)
    }

    func applicationWillTerminate(_ notification: Notification) {
        try? FileManager.default.removeItem(atPath: "/tmp/com.dsh.sidecar-fit.watch.pid")
    }

    @objc private func onScreenParamsChanged(_ note: Notification) {
        scheduleDebouncedCheck(delay: 0.35, fromCallback: true)
    }

    func scheduleDebouncedCheck(delay: TimeInterval, fromCallback: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.debounceTimer?.invalidate()
            self.debounceTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                self?.checkNow(fromCallback: fromCallback)
            }
        }
    }

    private func checkNow(fromCallback: Bool) {
        let now = CFAbsoluteTimeGetCurrent()
        let states = inspectSidecarDisplays()
        let activeIDs = Set(states.map { $0.display })

        for id in Array(firstBrokenAt.keys) where !activeIDs.contains(id) {
            firstBrokenAt.removeValue(forKey: id)
            lastAttemptAt.removeValue(forKey: id)
            failCount.removeValue(forKey: id)
        }

        for st in states {
            let d = st.display
            if !st.needsFix {
                firstBrokenAt.removeValue(forKey: d)
                failCount.removeValue(forKey: d)
                continue
            }

            if firstBrokenAt[d] == nil {
                firstBrokenAt[d] = now
            }

            // On timer polling (1x1 bounds hang), wait 0.8s after first detection so
            // SidecarDisplayAgent's CGXVirtualDisplayApply + WindowServer's initial pass
            // settle before we kick reconfiguration. On reconfiguration callback, WindowServer
            // already finished so act right after the 0.35s debounce.
            let brokenAge = now - (firstBrokenAt[d] ?? now)
            if !fromCallback && brokenAge < 0.8 {
                scheduleDebouncedCheck(delay: max(0.2, 0.85 - brokenAge), fromCallback: false)
                continue
            }

            let fails = failCount[d] ?? 0
            let cooldown: TimeInterval = (fails >= 5) ? 15.0 : 2.0
            if let last = lastAttemptAt[d], (now - last) < cooldown {
                continue
            }

            lastAttemptAt[d] = now
            _ = fixSidecarState(st, verbose: true)
            failCount[d] = fails + 1
        }
    }
}

// MARK: - Main

let args = Set(CommandLine.arguments.dropFirst())
if args.contains("--list") || args.contains("--status") {
    runList()
} else if args.contains("--watch") {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let delegate = SidecarWatcher()
    app.delegate = delegate
    app.run()
} else {
    runOneShot(quietAuto: args.contains("--auto"))
}
