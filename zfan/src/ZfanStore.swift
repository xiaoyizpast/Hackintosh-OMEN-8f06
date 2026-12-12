import Foundation
import SwiftUI
import AppKit

// MARK: - Modes & Enums

enum PerformanceMode: String, CaseIterable, Identifiable {
    case eco = "eco"
    case office = "office"
    case balanced = "balanced"
    case turbo = "turbo"
    case custom = "custom"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eco: return "静音"
        case .office: return "办公"
        case .balanced: return "均衡"
        case .turbo: return "狂暴"
        case .custom: return "自定义"
        }
    }

    var subtitle: String {
        switch self {
        case .eco: return "25W · 2.2G"
        case .office: return "35W · 3.3G"
        case .balanced: return "45W · 3.9G"
        case .turbo: return "55W · 满血"
        case .custom: return "手动微调"
        }
    }

    var symbol: String {
        switch self {
        case .eco: return "leaf.fill"
        case .office: return "laptopcomputer"
        case .balanced: return "gauge.with.dots.needle.50percent"
        case .turbo: return "flame.fill"
        case .custom: return "slider.horizontal.3"
        }
    }

    var tint: Color {
        switch self {
        case .eco: return .green
        case .office: return .cyan
        case .balanced: return .blue
        case .turbo: return .orange
        case .custom: return .purple
        }
    }

    static let quickModes: [PerformanceMode] = [.eco, .office, .balanced, .turbo]
}

enum FanControlMode: String, CaseIterable, Identifiable {
    case auto = "auto"
    case fixed = "fixed"
    case curve = "curve"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自动 (BIOS)"
        case .fixed: return "固定转速"
        case .curve: return "温控曲线"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system = "system"
    case dark = "dark"
    case light = "light"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "深色"
        case .light: return "浅色"
        }
    }
}

// MARK: - Main Application Store

@MainActor
final class ZfanStore: ObservableObject {
    // Live telemetry
    @Published var snap = TelemetrySnapshot()
    @Published var cpuTempHistory: [Double] = []
    @Published var gpuTempHistory: [Double] = []
    @Published var fanRpmHistory: [Double] = []
    @Published var cpuPowerHistory: [Double] = []
    @Published var cpuFreqHistory: [Double] = []
    @Published var gpuClockHistory: [Double] = []
    @Published var systemPowerHistory: [Double] = []

    // Controls (bound to smooth sliders & mode cards)
    @Published var activeMode: PerformanceMode = .office
    @Published var cppcMaxPerf: Double = 115         // 37 .. highest (231)
    @Published var powerLimitWatts: Double = 35      // 15 .. 85
    @Published var powerUnlimited: Bool = false
    @Published var eppValue: Double = 192            // 0 (perf) .. 255 (eco)

    // Fan control
    @Published var fanMode: FanControlMode = .auto
    @Published var fixedFanPct: Double = 55          // 30 .. 90
    @Published var curvePoints: [CurvePoint] = ZfanStore.defaultCurve

    // Smart options
    @Published var batteryAutoEco: Bool = true
    @Published var batteryEcoEngaged: Bool = false
    @Published var gpuBoostAvailable: Bool = false
    @Published var gpuBoostOn: Bool = false
    @Published var gpuBoostAutoPower: Bool = true
    @Published var gpuBoostBusy: Bool = false

    // Preferences
    @Published var appearance: AppAppearance = .system
    @Published var hideDockIcon: Bool = true
    @Published var sbShowCPU: Bool = true
    @Published var sbShowGPU: Bool = false
    @Published var sbShowFan: Bool = false
    @Published var sbShowFreq: Bool = false
    @Published var sbShowPower: Bool = false
    @Published var launchAtLogin: Bool = false

    // Self-check & Logging
    @Published var selfCheckItems: [SelfCheckItem] = []
    @Published var isRunningSelfCheck: Bool = false
    @Published var logEnabled: Bool = false
    @Published var logTelemetry: Bool = false
    @Published var recentLogs: [LogEntry] = []

    // UI transient state
    @Published var statusToast: String? = nil
    @Published var isPinnedWindow: Bool = false
    var isPanelVisible: Bool = false

    static let defaultCurve: [CurvePoint] = [
        CurvePoint(id: 0, temp: 45, speed: 38),
        CurvePoint(id: 1, temp: 64, speed: 54),
        CurvePoint(id: 2, temp: 76, speed: 78),
        CurvePoint(id: 3, temp: 90, speed: 90),
    ]

    /// GPU-tier-aware default fan curve (higher-TGP RTX 5070 Ti 140W / RTX 5080 175W ramp earlier to protect VRAM/VRM)
    static func defaultCurve(for gpu: GPUIdentity) -> [CurvePoint] {
        if gpu.maxTgpWatts >= 170 {
            // RTX 5080 / 5090 Laptop (up to 175W TGP)
            return [
                CurvePoint(id: 0, temp: 42, speed: 42),
                CurvePoint(id: 1, temp: 60, speed: 62),
                CurvePoint(id: 2, temp: 72, speed: 82),
                CurvePoint(id: 3, temp: 84, speed: 90),
            ]
        } else if gpu.maxTgpWatts >= 135 {
            // RTX 5070 Ti Laptop (up to 140W TGP)
            return [
                CurvePoint(id: 0, temp: 44, speed: 40),
                CurvePoint(id: 1, temp: 62, speed: 58),
                CurvePoint(id: 2, temp: 74, speed: 80),
                CurvePoint(id: 3, temp: 86, speed: 90),
            ]
        }
        return defaultCurve
    }

    var effectiveThermalTemp: Double {
        let cpuT = Double(snap.cpuTemp)
        let gpuWeighted = snap.gpuTemp > 0 ? (Double(snap.gpuTemp) + snap.gpuInfo.thermalBiasC) : 0.0
        return max(cpuT, gpuWeighted)
    }

    var onStatusBarUpdate: ((String) -> Void)?
    var onAppearanceChange: ((AppAppearance) -> Void)?
    var onDockPolicyChange: ((Bool) -> Void)?

    private var pollTimer: Timer?
    private var cppcDebounce: DispatchWorkItem?
    private var powerDebounce: DispatchWorkItem?
    private var fanDebounce: DispatchWorkItem?
    private var toastClearWork: DispatchWorkItem?

    private var lastAppliedCurvePct: Int = -1
    private var batteryDebounceCount: Int = 0
    private var acDebounceCount: Int = 0
    private var boostBatteryTicks: Int = 0
    private var boostACTicks: Int = 0
    private var lastBoostAutoSourceAC: Bool? = nil
    private var telemetryTickCount: Int = 0
    private var isRestoring = false

    private let defaults = UserDefaults.standard

    init() {
        loadPreferences()
        refreshAutostartState()
        ZfanLogger.shared.configure(fileEnabled: logEnabled, telemetryEnabled: logTelemetry)
        ZfanLogger.shared.onEntriesUpdated = { [weak self] entries in
            Task { @MainActor in
                self?.recentLogs = entries
            }
        }
        ZfanLogger.shared.info("App", "Zfan 3.2.0 initialized (PID \(ProcessInfo.processInfo.processIdentifier))")
    }

    // MARK: Computed Helpers

    var cppcLowest: Int { max(snap.cppc.lowest, 37) }
    var cppcHighest: Int { max(snap.cppc.highest, 226) }

    var isFreqUnlimited: Bool {
        Int(cppcMaxPerf.rounded()) >= cppcHighest
    }

    var targetFreqLabel: String {
        let p = Int(cppcMaxPerf.rounded())
        if p >= cppcHighest { return "不限 (满血)" }
        let mhz = CPPCState.estimatedMHz(perf: p, lowest: cppcLowest, highest: cppcHighest)
        return String(format: "%.2f GHz", Double(mhz) / 1000.0)
    }

    var targetPowerLabel: String {
        powerUnlimited ? "不限 (0xFE)" : "\(Int(powerLimitWatts.rounded())) W"
    }

    var eppSemanticLabel: String {
        let v = Int(eppValue.rounded())
        switch v {
        case 0..<32: return "性能 (\(v))"
        case 32..<96: return "偏性能 (\(v))"
        case 96..<160: return "平衡 (\(v))"
        case 160..<224: return "偏省电 (\(v))"
        default: return "极致省电 (\(v))"
        }
    }

    var statusBarTitle: String {
        var parts: [String] = []
        if sbShowCPU {
            parts.append(snap.ecOK ? "\(snap.cpuTemp)°C" : "--°C")
        }
        if sbShowGPU, snap.gpuTemp > 0 { parts.append("G\(snap.gpuTemp)°") }
        if sbShowFreq, snap.cpuMHz > 0 { parts.append(String(format: "%.1fG", snap.cpuMHz / 1000.0)) }
        if sbShowPower, snap.cpuWatts > 0 { parts.append(String(format: "%.0fW", snap.cpuWatts)) }
        if sbShowFan, snap.fan1 > 0 { parts.append("\(snap.fan1)") }
        return parts.isEmpty ? "" : " " + parts.joined(separator: " ")
    }

    var selfCheckPassCount: Int { selfCheckItems.filter { $0.status == .pass }.count }
    var selfCheckWarnCount: Int { selfCheckItems.filter { $0.status == .warn }.count }
    var selfCheckFailCount: Int { selfCheckItems.filter { $0.status == .fail }.count }

    // MARK: Lifecycle

    func start() {
        // Initial read, then apply saved state
        HardwareBridge.shared.sampleAsync(includeSlowMetrics: true) { [weak self] s in
            guard let self = self else { return }
            self.handleSnapshot(s)
            // If first launch with no saved profile, sync sliders from live hardware!
            if self.defaults.object(forKey: "zfan3_initialized") == nil {
                if s.cppc.supported && s.cppc.maxPerf >= s.cppc.lowest {
                    self.cppcMaxPerf = Double(s.cppc.maxPerf)
                    self.eppValue = Double(s.cppc.epp)
                }
                if s.ecpl.supported && s.ecpl.ospt > 0 {
                    if s.ecpl.isUnlimited {
                        self.powerUnlimited = true
                    } else {
                        self.powerUnlimited = false
                        self.powerLimitWatts = Double(min(max(s.ecpl.ospt, 15), 85))
                    }
                }
                if self.defaults.array(forKey: "curve") == nil {
                    self.curvePoints = Self.defaultCurve(for: s.gpuInfo)
                }
                self.defaults.set(true, forKey: "zfan3_initialized")
                self.detectActiveMode()
                self.savePreferences()
            } else {
                self.applyAllSavedToHardware()
            }
        }

        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollOnce()
            }
        }
        RunLoop.main.add(pollTimer!, forMode: .common)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            ZfanLogger.shared.info("Power", "System will sleep -> restoring BIOS auto fan")
            HardwareBridge.shared.setFanAutoSync()
            Task { @MainActor in self?.lastAppliedCurvePct = -1 }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            ZfanLogger.shared.info("Power", "System woke -> re-applying saved hardware profile")
            Task { @MainActor in
                self?.lastAppliedCurvePct = -1
                self?.applyAllSavedToHardware()
            }
        }
    }

    func pollOnce(forceFull: Bool = false) {
        let needSlow = forceFull || isPanelVisible || isPinnedWindow || sbShowFreq || sbShowPower || (logEnabled && logTelemetry)
        HardwareBridge.shared.sampleAsync(includeSlowMetrics: needSlow) { [weak self] s in
            guard let self = self else { return }
            var merged = s
            if !needSlow {
                // Preserve last known detailed metrics while panel is hidden to avoid 150ms kernel IODelay spins
                merged.cpuMHz = self.snap.cpuMHz
                merged.cpuWatts = self.snap.cpuWatts
                merged.gpuUtil = self.snap.gpuUtil
                merged.vramUsedMB = self.snap.vramUsedMB
                merged.nvrmOK = self.snap.nvrmOK
                merged.gpuCoreMHz = self.snap.gpuCoreMHz
                merged.gpuMemMHz = self.snap.gpuMemMHz
                merged.gpuPState = self.snap.gpuPState
            }
            self.handleSnapshot(merged)
        }
    }

    func setPanelVisible(_ visible: Bool) {
        isPanelVisible = visible
        if visible {
            pollOnce(forceFull: true)
        }
    }

    private func handleSnapshot(_ s: TelemetrySnapshot) {
        snap = s
        gpuBoostAvailable = s.gpuBoostAvailable
        if !gpuBoostBusy {
            gpuBoostOn = s.gpuBoostOn
        }
        if s.ecOK {
            appendHistory(&cpuTempHistory, Double(s.cpuTemp))
            appendHistory(&gpuTempHistory, Double(s.gpuTemp))
            appendHistory(&fanRpmHistory, Double((s.fan1 + s.fan2) / 2))
        }
        if s.cpuWatts > 0 {
            appendHistory(&cpuPowerHistory, s.cpuWatts)
        }
        if s.cpuMHz > 0 {
            appendHistory(&cpuFreqHistory, s.cpuMHz)
        }
        if s.gpuCoreMHz > 0 {
            appendHistory(&gpuClockHistory, Double(s.gpuCoreMHz))
        }
        if let sysW = s.systemTotalWatts {
            appendHistory(&systemPowerHistory, sysW)
        } else if s.cpuWatts > 0 {
            appendHistory(&systemPowerHistory, s.cpuWatts)
        }

        // Optional periodic telemetry log (every 5 ticks = 10s)
        telemetryTickCount += 1
        if logTelemetry && (telemetryTickCount % 5 == 0) {
            let sysStr = s.systemTotalWatts.map { String(format: "%.1fW", $0) } ?? "AC"
            ZfanLogger.shared.telemetry(String(
                format: "CPU=%d°C %.2fGHz %.1fW | GPU=%d°C %dMHz(mem %dMHz %@) %d%% | Sys=%@ | Fan=%d/%dRPM Bat=%d%%",
                s.cpuTemp, s.cpuMHz / 1000.0, s.cpuWatts,
                s.gpuTemp, s.gpuCoreMHz, s.gpuMemMHz, s.gpuPStateLabel, s.gpuUtil,
                sysStr, s.fan1, s.fan2, s.batteryPct
            ))
        }

        // Apply custom fan curve if enabled (dual-sensor CPU + GPU with TGP-tier thermal bias)
        if fanMode == .curve, s.ecOK {
            let effTemp = effectiveThermalTemp
            var target = evaluateCurve(temp: effTemp)
            if s.cpuTemp >= 95 || s.gpuTemp >= 86 { target = 90 }
            if lastAppliedCurvePct < 0 || abs(target - lastAppliedCurvePct) >= 3 {
                lastAppliedCurvePct = target
                ZfanLogger.shared.info("Curve", "CPU=\(s.cpuTemp)°C GPU=\(s.gpuTemp)°C (eff=\(Int(effTemp.rounded()))°C, \(s.gpuInfo.shortName)) -> target fan \(target)%")
                HardwareBridge.shared.setFanAsync("\(target)")
            }
        }

        // Smart battery auto power-save with 2-tick hysteresis
        if batteryAutoEco {
            if !s.onAC {
                acDebounceCount = 0
                batteryDebounceCount += 1
                if !batteryEcoEngaged && batteryDebounceCount >= 2 {
                    batteryEcoEngaged = true
                    ZfanLogger.shared.info("Battery", "Switched to battery eco profile (25W, CPPC 37:76:255)")
                    if s.cppc.supported {
                        HardwareBridge.shared.setCPPCAsync(minPerf: cppcLowest, maxPerf: 76, epp: 255)
                    }
                    if s.ecpl.supported {
                        HardwareBridge.shared.setECPowerLimitAsync("25")
                    }
                    showToast("已切换电池省电（25W · 2.2 GHz）")
                }
            } else {
                batteryDebounceCount = 0
                acDebounceCount += 1
                if batteryEcoEngaged && acDebounceCount >= 2 {
                    batteryEcoEngaged = false
                    ZfanLogger.shared.info("Battery", "AC restored -> re-applying user performance profile")
                    applyPerformanceToHardware()
                    showToast("已接通电源，恢复性能设定")
                }
            }
        }

        // Automatic AC/Battery GPU Boost switching (2-tick hysteresis; respects manual toggles until power source changes)
        if gpuBoostAvailable && gpuBoostAutoPower && !gpuBoostBusy {
            if s.onAC {
                boostBatteryTicks = 0
                boostACTicks += 1
                if lastBoostAutoSourceAC != true && boostACTicks >= 2 {
                    lastBoostAutoSourceAC = true
                    if !s.gpuBoostOn {
                        setGPUBoost(true, reason: "插电自动开启 GPU 满频")
                    }
                }
            } else {
                boostACTicks = 0
                boostBatteryTicks += 1
                if lastBoostAutoSourceAC != false && boostBatteryTicks >= 2 {
                    lastBoostAutoSourceAC = false
                    if s.gpuBoostOn {
                        setGPUBoost(false, reason: "拔电自动关闭 GPU 满频省电")
                    }
                }
            }
        }

        onStatusBarUpdate?(statusBarTitle)
    }

    private func appendHistory(_ arr: inout [Double], _ value: Double) {
        arr.append(value)
        if arr.count > 60 { arr.removeFirst(arr.count - 60) }
    }

    // MARK: Actions

    func selectMode(_ mode: PerformanceMode) {
        guard mode != .custom else { return }
        activeMode = mode
        batteryEcoEngaged = false
        switch mode {
        case .eco:
            cppcMaxPerf = 76
            powerLimitWatts = 25
            powerUnlimited = false
            eppValue = 255
            fanMode = .auto
        case .office:
            cppcMaxPerf = 115
            powerLimitWatts = 35
            powerUnlimited = false
            eppValue = 192
            fanMode = .auto
        case .balanced:
            cppcMaxPerf = 135
            powerLimitWatts = 45
            powerUnlimited = false
            eppValue = 128
            fanMode = .curve
        case .turbo:
            cppcMaxPerf = Double(cppcHighest)
            powerLimitWatts = 55
            powerUnlimited = false
            eppValue = 0
            fanMode = .fixed
            fixedFanPct = 80
        case .custom:
            break
        }
        savePreferences()
        ZfanLogger.shared.info("Mode", "Selected \(mode.rawValue) (cppc=\(Int(cppcMaxPerf)), pl=\(Int(powerLimitWatts))W, epp=\(Int(eppValue)), fan=\(fanMode.rawValue))")
        applyAllSavedToHardware()
        showToast("已应用「\(mode.title)」模式")
    }

    func scheduleCPPCApply() {
        guard !isRestoring else { return }
        detectActiveMode()
        savePreferences()
        cppcDebounce?.cancel()
        let maxP = min(max(Int(cppcMaxPerf.rounded()), cppcLowest), cppcHighest)
        let epp = min(max(Int(eppValue.rounded()), 0), 255)
        let lo = cppcLowest
        let item = DispatchWorkItem { [weak self] in
            HardwareBridge.shared.setCPPCAsync(minPerf: lo, maxPerf: maxP, epp: epp) { ok, st in
                Task { @MainActor in
                    if ok { self?.snap.cppc = st }
                }
            }
        }
        cppcDebounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: item)
    }

    func resetFreqUnlimited() {
        cppcMaxPerf = Double(cppcHighest)
        scheduleCPPCApply()
        showToast("CPU 频率上限已恢复满血")
    }

    func schedulePowerApply() {
        guard !isRestoring else { return }
        detectActiveMode()
        savePreferences()
        powerDebounce?.cancel()
        let arg = powerUnlimited ? "unlimited" : "\(min(max(Int(powerLimitWatts.rounded()), 15), 85))"
        let item = DispatchWorkItem { [weak self] in
            HardwareBridge.shared.setECPowerLimitAsync(arg) { ok, st in
                Task { @MainActor in
                    if ok { self?.snap.ecpl = st }
                }
            }
        }
        powerDebounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: item)
    }

    func setFanMode(_ mode: FanControlMode) {
        fanMode = mode
        lastAppliedCurvePct = -1
        detectActiveMode()
        savePreferences()
        applyFanToHardware()
    }

    func scheduleFixedFanApply() {
        guard !isRestoring else { return }
        if fanMode != .fixed { fanMode = .fixed }
        detectActiveMode()
        savePreferences()
        fanDebounce?.cancel()
        let pct = min(max(Int(fixedFanPct.rounded()), 30), 90)
        let item = DispatchWorkItem {
            HardwareBridge.shared.setFanAsync("\(pct)")
        }
        fanDebounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: item)
    }

    func updateCurvePoint(index: Int, temp: Double, speed: Double) {
        guard index >= 0 && index < curvePoints.count else { return }
        let minGap = 5.0
        let minT = (index == 0) ? 30.0 : curvePoints[index - 1].temp + minGap
        let maxT = (index == curvePoints.count - 1) ? 98.0 : curvePoints[index + 1].temp - minGap
        let clampedT = min(max(temp.rounded(), minT), maxT)
        let clampedS = min(max(speed.rounded(), 30.0), 90.0)
        curvePoints[index].temp = clampedT
        curvePoints[index].speed = clampedS
        lastAppliedCurvePct = -1
        savePreferences()
    }

    func resetDefaultCurve() {
        curvePoints = Self.defaultCurve(for: snap.gpuInfo)
        lastAppliedCurvePct = -1
        savePreferences()
        if fanMode == .curve { applyFanToHardware() }
        showToast("已恢复 \(snap.gpuInfo.shortName) 推荐温控曲线")
    }

    func evaluateCurve(temp: Double) -> Int {
        let pts = curvePoints.sorted { $0.temp < $1.temp }
        guard let first = pts.first, let last = pts.last else { return 50 }
        if temp <= first.temp { return min(max(Int(first.speed.rounded()), 30), 90) }
        if temp >= last.temp { return min(max(Int(last.speed.rounded()), 30), 90) }
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            if temp >= a.temp && temp <= b.temp {
                let span = b.temp - a.temp
                if span <= 0.001 { return min(max(Int(b.speed.rounded()), 30), 90) }
                let ratio = (temp - a.temp) / span
                let pct = a.speed + (b.speed - a.speed) * ratio
                return min(max(Int(pct.rounded()), 30), 90)
            }
        }
        return 50
    }

    func setBatteryAutoEco(_ enabled: Bool) {
        batteryAutoEco = enabled
        if !enabled && batteryEcoEngaged {
            batteryEcoEngaged = false
            applyPerformanceToHardware()
        }
        savePreferences()
    }

    func toggleGPUBoost() {
        setGPUBoost(!gpuBoostOn, reason: nil)
    }

    func setGPUBoost(_ enable: Bool, reason: String? = nil) {
        guard gpuBoostAvailable else {
            showToast("未检测到 NullMoth GPU boost 守护")
            return
        }
        gpuBoostBusy = true
        gpuBoostOn = enable
        HardwareBridge.shared.setGPUBoostAsync(enable) { [weak self] ok, actualOn in
            guard let self = self else { return }
            self.gpuBoostBusy = false
            self.gpuBoostOn = actualOn
            if ok {
                self.showToast(reason ?? (actualOn ? "GPU 满频已开启（2 秒内生效）" : "GPU 满频已关闭（恢复节能）"))
            } else {
                self.showToast("切换 GPU 满频失败，请检查免密助手权限")
            }
        }
    }

    func setGPUBoostAutoPower(_ enabled: Bool) {
        gpuBoostAutoPower = enabled
        defaults.set(enabled, forKey: "zfan3_gpuboost_auto")
        lastBoostAutoSourceAC = nil
        boostACTicks = 0
        boostBatteryTicks = 0
        ZfanLogger.shared.info("GPUBoost", "Auto AC/battery switching \(enabled ? "enabled" : "disabled")")
        if enabled && gpuBoostAvailable {
            let want = snap.onAC
            lastBoostAutoSourceAC = want
            if want != gpuBoostOn {
                setGPUBoost(want, reason: want ? "已联动电源：插电开启 GPU 满频" : "已联动电源：拔电关闭 GPU 满频")
            } else {
                showToast("已开启电源自动联动 GPU 满频")
            }
        } else {
            showToast("已关闭电源自动联动 GPU 满频")
        }
    }

    func setAppearance(_ mode: AppAppearance) {
        appearance = mode
        defaults.set(mode.rawValue, forKey: "appearanceMode")
        onAppearanceChange?(mode)
    }

    func setHideDockIcon(_ hide: Bool) {
        hideDockIcon = hide
        defaults.set(hide, forKey: "hideDockIcon")
        onDockPolicyChange?(hide)
    }

    func updateStatusBarPrefs() {
        defaults.set(sbShowCPU, forKey: "zfan3_sb_cpu")
        defaults.set(sbShowGPU, forKey: "zfan3_sb_gpu")
        defaults.set(sbShowFan, forKey: "zfan3_sb_fan")
        defaults.set(sbShowFreq, forKey: "zfan3_sb_freq")
        defaults.set(sbShowPower, forKey: "zfan3_sb_power")
        onStatusBarUpdate?(statusBarTitle)
    }

    // MARK: Self-Check & Logging Controls

    func runSelfCheck() {
        guard !isRunningSelfCheck else { return }
        isRunningSelfCheck = true
        HardwareBridge.shared.runSelfCheckAsync { [weak self] items in
            guard let self = self else { return }
            self.selfCheckItems = items
            self.isRunningSelfCheck = false
            let fail = items.filter { $0.status == .fail }.count
            let warn = items.filter { $0.status == .warn }.count
            if fail > 0 {
                self.showToast("环境自检完成：发现 \(fail) 项异常")
            } else if warn > 0 {
                self.showToast("环境自检完成：\(items.count - warn) 项正常，\(warn) 项提示")
            } else {
                self.showToast("环境自检全部通过（\(items.count)/\(items.count)）")
            }
        }
    }

    func copySelfCheckReport() {
        guard !selfCheckItems.isEmpty else {
            runSelfCheck()
            return
        }
        var lines = ["Zfan 3.2.0 环境自检报告 (\(ZfanLogger.lineTimeFormatter.string(from: Date())))"]
        for it in selfCheckItems {
            let icon = it.status == .pass ? "✅" : (it.status == .warn ? "⚠️" : "❌")
            lines.append("\(icon) \(it.title)：\(it.detail)")
            if let h = it.hint { lines.append("   建议：\(h)") }
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        showToast("已复制自检报告到剪贴板")
    }

    func setLogEnabled(_ enabled: Bool) {
        logEnabled = enabled
        defaults.set(enabled, forKey: "zfan3_log_enabled")
        ZfanLogger.shared.configure(fileEnabled: logEnabled, telemetryEnabled: logTelemetry)
        if enabled {
            ZfanLogger.shared.flushMemoryToFileIfNeeded()
            showToast("日志输出已开启（~/Library/Logs/Zfan/zfan.log）")
        } else {
            ZfanLogger.shared.info("Logger", "File logging disabled by user")
            showToast("已关闭日志文件写入")
        }
    }

    func setLogTelemetry(_ enabled: Bool) {
        logTelemetry = enabled
        defaults.set(enabled, forKey: "zfan3_log_telemetry")
        ZfanLogger.shared.configure(fileEnabled: logEnabled, telemetryEnabled: logTelemetry)
        ZfanLogger.shared.info("Logger", "Telemetry logging \(enabled ? "enabled" : "disabled")")
    }

    func openLogFolder() {
        ZfanLogger.shared.flushMemoryToFileIfNeeded { path in
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }

    func copyRecentLogs() {
        let text = ZfanLogger.shared.recentTextSync(limit: 150)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast("已复制最近日志到剪贴板")
    }

    func clearLogs() {
        ZfanLogger.shared.clearLogs { [weak self] in
            self?.showToast("已清空日志记录")
        }
    }

    // MARK: Login Autostart (Unified check for /Library & ~/Library, zero duplicates!)

    private var globalAgentPath: String { "/Library/LaunchAgents/com.local.fancontrol.plist" }
    private var userAgentPath: String { NSHomeDirectory() + "/Library/LaunchAgents/com.local.fancontrol.plist" }

    func refreshAutostartState() {
        let fm = FileManager.default
        launchAtLogin = fm.fileExists(atPath: globalAgentPath) || fm.fileExists(atPath: userAgentPath)
    }

    func setLaunchAtLogin(_ enable: Bool) {
        let fm = FileManager.default
        if enable {
            // If system-wide LaunchAgent already exists from setup.sh, don't create a duplicate user agent!
            if fm.fileExists(atPath: globalAgentPath) {
                launchAtLogin = true
                showToast("系统级登录自启已启用")
                return
            }
            let dir = NSHomeDirectory() + "/Library/LaunchAgents"
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
              <key>Label</key><string>com.local.fancontrol.user</string>
              <key>ProgramArguments</key><array><string>/Applications/Zfan.app/Contents/MacOS/FanControl</string></array>
              <key>RunAtLoad</key><true/>
              <key>LimitLoadToSessionType</key><string>Aqua</string>
            </dict></plist>
            """
            try? plist.write(toFile: userAgentPath, atomically: true, encoding: .utf8)
            runProcess("/bin/launchctl", ["bootstrap", "gui/\(getuid())", userAgentPath])
            launchAtLogin = true
        } else {
            if fm.fileExists(atPath: userAgentPath) {
                runProcess("/bin/launchctl", ["bootout", "gui/\(getuid())", userAgentPath])
                try? fm.removeItem(atPath: userAgentPath)
            }
            if fm.fileExists(atPath: globalAgentPath) {
                runProcess("/bin/launchctl", ["bootout", "gui/\(getuid())/com.local.fancontrol"])
                showToast("已停用当前会话自启（彻底删除需 sudo 移除 /Library/LaunchAgents）")
            }
            refreshAutostartState()
        }
    }

    private func runProcess(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }

    // MARK: Hardware Sync & Persistence

    func applyPerformanceToHardware() {
        let maxP = min(max(Int(cppcMaxPerf.rounded()), cppcLowest), cppcHighest)
        let epp = min(max(Int(eppValue.rounded()), 0), 255)
        HardwareBridge.shared.setCPPCAsync(minPerf: cppcLowest, maxPerf: maxP, epp: epp)
        let plArg = powerUnlimited ? "unlimited" : "\(min(max(Int(powerLimitWatts.rounded()), 15), 85))"
        HardwareBridge.shared.setECPowerLimitAsync(plArg)
    }

    func applyFanToHardware() {
        switch fanMode {
        case .auto:
            lastAppliedCurvePct = -1
            HardwareBridge.shared.setFanAsync("auto")
        case .fixed:
            let pct = min(max(Int(fixedFanPct.rounded()), 30), 90)
            HardwareBridge.shared.setFanAsync("\(pct)")
        case .curve:
            lastAppliedCurvePct = -1
            if snap.ecOK {
                let target = evaluateCurve(temp: effectiveThermalTemp)
                lastAppliedCurvePct = target
                HardwareBridge.shared.setFanAsync("\(target)")
            }
        }
    }

    func applyAllSavedToHardware() {
        applyPerformanceToHardware()
        applyFanToHardware()
    }

    private func detectActiveMode() {
        let p = Int(cppcMaxPerf.rounded())
        let w = Int(powerLimitWatts.rounded())
        let e = Int(eppValue.rounded())
        if !powerUnlimited && p == 76 && w == 25 && e == 255 && fanMode == .auto {
            activeMode = .eco
        } else if !powerUnlimited && p == 115 && w == 35 && e == 192 && fanMode == .auto {
            activeMode = .office
        } else if !powerUnlimited && p == 135 && w == 45 && e == 128 && fanMode == .curve {
            activeMode = .balanced
        } else if !powerUnlimited && p >= cppcHighest && w == 55 && e == 0 && fanMode == .fixed && Int(fixedFanPct.rounded()) == 80 {
            activeMode = .turbo
        } else {
            activeMode = .custom
        }
    }

    func showToast(_ message: String) {
        statusToast = message
        toastClearWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) {
                self?.statusToast = nil
            }
        }
        toastClearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }

    func exportDiagnostics() {
        showToast("正在生成诊断报告…")
        HardwareBridge.shared.runDiagnostics { [weak self] path in
            self?.showToast("已导出到桌面：\(URL(fileURLWithPath: path).lastPathComponent)")
        }
    }

    // MARK: Persistence (compatible with zfan-boot.sh)

    private func loadPreferences() {
        isRestoring = true
        defer { isRestoring = false }

        if let m = defaults.string(forKey: "zfan3_mode"), let mode = PerformanceMode(rawValue: m) {
            activeMode = mode
        }
        let savedMax = defaults.integer(forKey: "cppcMax")
        if savedMax >= 37 { cppcMaxPerf = Double(savedMax) }

        if let savedPL = defaults.string(forKey: "ecPowerLimit") {
            if savedPL == "unlimited" {
                powerUnlimited = true
            } else if let w = Int(savedPL), w >= 15, w <= 85 {
                powerUnlimited = false
                powerLimitWatts = Double(w)
            }
        }

        if defaults.object(forKey: "zfan3_epp") != nil {
            eppValue = Double(min(max(defaults.integer(forKey: "zfan3_epp"), 0), 255))
        } else {
            let legacyIdx = defaults.integer(forKey: "eppPreset")
            let map = [128, 0, 64, 128, 192, 255]
            eppValue = Double(map[min(max(legacyIdx, 0), 5)])
        }

        if let fm = defaults.string(forKey: "zfan3_fanMode"), let mode = FanControlMode(rawValue: fm) {
            fanMode = mode
        } else if defaults.bool(forKey: "curveOn") {
            fanMode = .curve
        } else if let fp = defaults.string(forKey: "fanPreset"), let pct = Int(fp) {
            fanMode = .fixed
            fixedFanPct = Double(min(max(pct, 30), 90))
        }

        if defaults.object(forKey: "zfan3_fixedFanPct") != nil {
            fixedFanPct = Double(min(max(defaults.integer(forKey: "zfan3_fixedFanPct"), 30), 90))
        }

        if let pts = defaults.array(forKey: "curve") as? [[Double]], pts.count == 4 {
            curvePoints = pts.enumerated().map { idx, pair in
                CurvePoint(id: idx,
                           temp: min(max(pair[0], 30), 98),
                           speed: min(max(pair[1], 30), 90))
            }
        }

        if defaults.object(forKey: "batteryAuto") != nil {
            batteryAutoEco = defaults.bool(forKey: "batteryAuto")
        }
        if defaults.object(forKey: "zfan3_gpuboost_auto") != nil {
            gpuBoostAutoPower = defaults.bool(forKey: "zfan3_gpuboost_auto")
        }
        if let ap = defaults.string(forKey: "appearanceMode"), let m = AppAppearance(rawValue: ap) {
            appearance = m
        }
        if defaults.object(forKey: "hideDockIcon") != nil {
            hideDockIcon = defaults.bool(forKey: "hideDockIcon")
        }
        if defaults.object(forKey: "zfan3_sb_cpu") != nil { sbShowCPU = defaults.bool(forKey: "zfan3_sb_cpu") }
        sbShowGPU = defaults.bool(forKey: "zfan3_sb_gpu")
        sbShowFan = defaults.bool(forKey: "zfan3_sb_fan")
        sbShowFreq = defaults.bool(forKey: "zfan3_sb_freq")
        sbShowPower = defaults.bool(forKey: "zfan3_sb_power")
        logEnabled = defaults.bool(forKey: "zfan3_log_enabled")
        logTelemetry = defaults.bool(forKey: "zfan3_log_telemetry")
    }

    func savePreferences() {
        let maxP = min(max(Int(cppcMaxPerf.rounded()), cppcLowest), cppcHighest)
        let epp = min(max(Int(eppValue.rounded()), 0), 255)
        let plStr = powerUnlimited ? "unlimited" : "\(min(max(Int(powerLimitWatts.rounded()), 15), 85))"
        let fixedPct = min(max(Int(fixedFanPct.rounded()), 30), 90)
        let fanPresetStr = (fanMode == .fixed) ? "\(fixedPct)" : "auto"

        defaults.set(true, forKey: "zfan3_initialized")
        defaults.set(activeMode.rawValue, forKey: "zfan3_mode")
        defaults.set(maxP, forKey: "cppcMax")
        defaults.set(plStr, forKey: "ecPowerLimit")
        defaults.set(epp, forKey: "zfan3_epp")
        defaults.set(fanMode.rawValue, forKey: "zfan3_fanMode")
        defaults.set(fixedPct, forKey: "zfan3_fixedFanPct")
        defaults.set(fanPresetStr, forKey: "fanPreset")
        defaults.set(fanMode == .curve, forKey: "curveOn")
        defaults.set(batteryAutoEco, forKey: "batteryAuto")
        defaults.set(curvePoints.map { [$0.temp, $0.speed] }, forKey: "curve")

        // Map continuous EPP to closest legacy preset index for backward compatibility with zfan-boot.sh
        let eppIdx: Int
        switch epp {
        case 0..<32: eppIdx = 1
        case 32..<96: eppIdx = 2
        case 96..<160: eppIdx = 3
        case 160..<224: eppIdx = 4
        default: eppIdx = 5
        }
        defaults.set(eppIdx, forKey: "eppPreset")

        writeBootState(fanPreset: fanPresetStr, curveOn: fanMode == .curve, eppIdx: eppIdx, eppRaw: epp, cppcMax: maxP, ecpl: plStr)
    }

    private func writeBootState(fanPreset: String, curveOn: Bool, eppIdx: Int, eppRaw: Int, cppcMax: Int, ecpl: String) {
        var dict: [String: Any] = [
            "fanPreset": fanPreset,
            "curveOn": curveOn,
            "eppPreset": eppIdx,
            "eppRaw": eppRaw,
            "cppcMax": cppcMax,
            "ecPowerLimit": ecpl,
            "cpbOff": false,
            "batteryAuto": batteryAutoEco,
            "updated": Date().timeIntervalSince1970,
        ]
        for (i, pt) in curvePoints.enumerated() where i < 4 {
            dict["curve\(i)x"] = pt.temp
            dict["curve\(i)y"] = pt.speed
        }
        (dict as NSDictionary).write(toFile: "/Users/Shared/zfan-state.plist", atomically: true)
    }
}
