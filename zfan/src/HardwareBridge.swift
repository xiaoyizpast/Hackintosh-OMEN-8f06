import Foundation
import IOKit
import IOKit.ps

// MARK: - Telemetry Models

struct CPPCState: Equatable {
    var supported = false
    var enabled = false
    var lowest = 37
    var lowNonlinear = 45
    var nominal = 76
    var highest = 231
    var minPerf = 37
    var maxPerf = 231
    var epp = 128
    var estMaxMHz = 5500

    static func estimatedMHz(perf: Int, lowest: Int = 37, highest: Int = 231) -> Int {
        if perf >= highest { return 5500 }
        if perf <= lowest { return 608 }
        // Calibrated linear fit on Ryzen 9 9955HX (45..155 -> perf * 28.65 MHz)
        return min(5500, Int((Double(perf) * 28.65).rounded()))
    }

    static func perfForMHz(_ mhz: Int, lowest: Int = 37, highest: Int = 231) -> Int {
        if mhz >= 5400 { return highest }
        if mhz <= 900 { return lowest }
        let p = Int((Double(mhz) / 28.65).rounded())
        return min(max(p, lowest), highest)
    }
}

struct ECPLState: Equatable {
    var supported = false
    var ospl = 55
    var ospt = 55
    var ofpt = 0
    var err = 0

    var isUnlimited: Bool { ospl == 0xFE || ospt == 0xFE }
}

struct TelemetrySnapshot: Equatable {
    var fan1 = 0
    var fan2 = 0
    var cpuTemp = 0
    var gpuTemp = 0
    var fanManual = false
    var ecOK = false

    var memUsedGB = 0.0
    var memTotalGB = 32.0
    var vramUsedMB = 0.0
    var vramTotalMB = 8192.0
    var gpuUtil = 0
    var load1 = 0.0

    // Live NVRM Blackwell GPU Clocks & P-State
    var nvrmOK = false
    var gpuCoreMHz = 0
    var gpuMemMHz = 0
    var gpuPState = -1

    var cpuMHz = 0.0
    var cpuWatts = 0.0
    var onAC = true
    var batteryPct = -1
    var batteryVoltageV = 0.0
    var batteryCurrentA = 0.0
    var batteryIsCharging = false
    var systemTotalWatts: Double? = nil   // Exact real total system power on battery (V * |A|)
    var chargeWatts: Double? = nil        // Exact real battery charging power on AC
    var otherPlatformWatts: Double? = nil // systemTotalWatts - cpuWatts (GPU + display + board)

    var gpuBoostAvailable = false
    var gpuBoostOn = false

    var cppc = CPPCState()
    var ecpl = ECPLState()
    var timestamp = Date()

    var gpuPStateLabel: String {
        gpuPState >= 0 ? "P\(gpuPState)" : "--"
    }
}

struct CurvePoint: Identifiable, Equatable, Codable {
    var id: Int
    var temp: Double   // 30..100 °C
    var speed: Double  // 30..90 %
}

enum SelfCheckStatus: String, Equatable {
    case pass
    case warn
    case fail
}

struct SelfCheckItem: Identifiable, Equatable {
    let id: String
    let title: String
    let status: SelfCheckStatus
    let detail: String
    let hint: String?
}

// MARK: - Background Hardware Bridge (Zero Main-Thread Blocking)

final class HardwareBridge {
    static let shared = HardwareBridge()
    private let queue = DispatchQueue(label: "com.local.zfan.hardware", qos: .utility)

    private let pageSize: Double = {
        var sz: vm_size_t = 0
        host_page_size(mach_host_self(), &sz)
        return Double(sz)
    }()

    private var amdUC: io_connect_t = 0
    private let nvrm = NVRMTelemetry()
    private var lastValidCpuMHz: Double = 0.0
    private var zeroCpuFreqStreak: Int = 0

    private init() {}

    // MARK: Sysctl Primitives

    func readSysctl(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size + 1)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    func writeSysctl(_ name: String, _ value: String) -> Bool {
        return value.withCString { ptr in
            sysctlbyname(name, nil, nil, UnsafeMutableRawPointer(mutating: ptr), strlen(ptr)) == 0
        }
    }

    // MARK: Async Polling

    func sampleAsync(includeSlowMetrics: Bool = true, completion: @escaping (TelemetrySnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let snap = self.sampleSync(includeSlowMetrics: includeSlowMetrics)
            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    private func sampleSync(includeSlowMetrics: Bool) -> TelemetrySnapshot {
        var s = TelemetrySnapshot()
        s.timestamp = Date()

        // 1. EC fan & temps
        if let raw = readSysctl("kern.ecfan") {
            s.ecOK = true
            for token in raw.split(separator: " ") {
                let kv = token.split(separator: "=")
                guard kv.count == 2 else { continue }
                let key = String(kv[0])
                let val = Int(kv[1]) ?? 0
                switch key {
                case "fan1": s.fan1 = val
                case "fan2": s.fan2 = val
                case "cpu": s.cpuTemp = val
                case "gpu": s.gpuTemp = val
                case "manual": s.fanManual = (val == 1)
                default: break
                }
            }
        }

        // 2. Memory
        let (usedGB, totalGB) = readMemory()
        s.memUsedGB = usedGB
        s.memTotalGB = totalGB

        // 3. GPU utilization, VRAM, and live NVRM clocks / P-State (only when panel open / detailed poll)
        if includeSlowMetrics {
            let (util, vram) = readGPU()
            s.gpuUtil = util
            s.vramUsedMB = vram
            let gpuClk = nvrm.sample()
            s.nvrmOK = gpuClk.available
            s.gpuCoreMHz = gpuClk.coreMHz
            s.gpuMemMHz = gpuClk.memMHz
            s.gpuPState = gpuClk.pstate
        }

        // 4. Load average
        var loads = [Double](repeating: 0, count: 3)
        getloadavg(&loads, 3)
        s.load1 = loads[0]

        // 5. Battery, AC, Voltage/Current/System Power & NullMoth GPU Boost status
        let bat = readBatteryDetailed()
        s.onAC = bat.onAC
        s.batteryPct = bat.pct
        s.batteryVoltageV = bat.voltageV
        s.batteryCurrentA = bat.currentA
        s.batteryIsCharging = bat.isCharging
        let (gbAvail, gbOn) = readGPUBoostStatus()
        s.gpuBoostAvailable = gbAvail
        s.gpuBoostOn = gbOn

        // 6. CPPC & ECPL
        s.cppc = readCPPC()
        s.ecpl = readECPL()

        // 7. Slow MSR sampling (50ms + 100ms in kernel, safe on background queue!)
        if includeSlowMetrics {
            if let fStr = readSysctl("kern.cpufreq"), let f = Double(fStr), f > 100 {
                s.cpuMHz = f
                lastValidCpuMHz = f
                zeroCpuFreqStreak = 0
            } else {
                // kern.cpufreq can transiently return 0 when APERF/MPERF migrates core during 50ms IODelay
                zeroCpuFreqStreak += 1
                s.cpuMHz = (zeroCpuFreqStreak <= 3) ? lastValidCpuMHz : 0.0
            }
            if let wStr = readSysctl("kern.cpupower"), let w = Double(wStr), w >= 0 {
                s.cpuWatts = w
            }
        }

        // 8. Real System Total Power (on battery) / Charging Power (on AC)
        let rawBatW = abs(s.batteryVoltageV * s.batteryCurrentA)
        if !s.onAC && s.batteryCurrentA < -0.02 && rawBatW > 1.0 {
            s.systemTotalWatts = rawBatW
            if s.cpuWatts > 0 && rawBatW >= s.cpuWatts {
                s.otherPlatformWatts = rawBatW - s.cpuWatts
            }
        } else if s.onAC && s.batteryIsCharging && s.batteryCurrentA > 0.02 && rawBatW > 0.5 {
            s.chargeWatts = rawBatW
        }

        return s
    }

    private func readMemory() -> (Double, Double) {
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, total) }
        let used = Double(stats.active_count + stats.wire_count + stats.compressor_page_count)
        return (used * pageSize / 1_073_741_824.0, total)
    }

    private func readGPU() -> (Int, Double) {
        var util = 0
        var vramMB = 0.0
        var iter: io_iterator_t = 0
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iter) == KERN_SUCCESS {
            var entry = IOIteratorNext(iter)
            while entry != 0 {
                var props: Unmanaged<CFMutableDictionary>?
                if IORegistryEntryCreateCFProperties(entry, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                   let dict = props?.takeRetainedValue() as? [String: Any] {
                    if let ps = dict["PerformanceStatistics"] as? [String: Any],
                       let u = ps["Device Utilization %"] as? Int {
                        util = max(util, u)
                    }
                    if let acc = dict["PerformanceStatisticsAccum"] as? [String: Any],
                       let b = acc["inUseVidMemoryBytes"] as? Int {
                        vramMB = max(vramMB, Double(b) / 1_048_576.0)
                    }
                }
                IOObjectRelease(entry)
                entry = IOIteratorNext(iter)
            }
            IOObjectRelease(iter)
        }
        return (util, vramMB)
    }

    private struct BatteryMetrics {
        var onAC: Bool = true
        var pct: Int = -1
        var voltageV: Double = 0.0
        var currentA: Double = 0.0
        var isCharging: Bool = false
    }

    private func readBatteryDetailed() -> BatteryMetrics {
        var m = BatteryMetrics()
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                if let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                   let cap = d[kIOPSCurrentCapacityKey] as? Int,
                   let maxc = d[kIOPSMaxCapacityKey] as? Int, maxc > 0 {
                    m.pct = cap * 100 / maxc
                }
            }
        }
        if let t = IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as? String {
            m.onAC = (t == "AC Power")
        }

        // Read real-time Voltage (mV) and signed InstantAmperage (mA) from AppleSmartBattery
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if svc != 0 {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any] {
                if let mv = dict["Voltage"] as? Int, mv > 0 {
                    m.voltageV = Double(mv) / 1000.0
                }
                if let rawAmp = dict["InstantAmperage"] as? NSNumber {
                    // IORegistry encodes signed 64-bit mA (negative when discharging on battery)
                    let signedMa = rawAmp.int64Value
                    m.currentA = Double(signedMa) / 1000.0
                } else if let rawAmp = dict["Amperage"] as? NSNumber {
                    m.currentA = Double(rawAmp.int64Value) / 1000.0
                }
                if let chg = dict["IsCharging"] as? Bool {
                    m.isCharging = chg
                }
                if let ext = dict["ExternalConnected"] as? Bool {
                    m.onAC = ext
                }
            }
            IOObjectRelease(svc)
        }
        return m
    }

    func readCPPC() -> CPPCState {
        var st = CPPCState()
        guard let raw = readSysctl("kern.cppc"), !raw.hasPrefix("unsupported") else { return st }
        st.supported = true
        for token in raw.split(separator: " ") {
            let kv = token.split(separator: "=")
            guard kv.count == 2 else { continue }
            let val = Int(kv[1]) ?? 0
            switch String(kv[0]) {
            case "en": st.enabled = (val == 1)
            case "lowest": st.lowest = val
            case "low_nl": st.lowNonlinear = val
            case "nominal": st.nominal = val
            case "highest": st.highest = val
            case "min": st.minPerf = val
            case "max": st.maxPerf = val
            case "epp": st.epp = val
            case "est_max_mhz": st.estMaxMHz = val
            default: break
            }
        }
        return st
    }

    func readECPL() -> ECPLState {
        var st = ECPLState()
        guard let raw = readSysctl("kern.ecpl") else { return st }
        st.supported = true
        for token in raw.split(separator: " ") {
            let kv = token.split(separator: "=")
            guard kv.count == 2 else { continue }
            let val = Int(kv[1]) ?? 0
            switch String(kv[0]) {
            case "ospl": st.ospl = val
            case "ospt": st.ospt = val
            case "ofpt": st.ofpt = val
            case "err": st.err = val
            default: break
            }
        }
        return st
    }

    // MARK: Async Hardware Commands (Serialized on Hardware Queue)

    func setFanAsync(_ value: String, completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            var v = value
            if let pct = Int(v) {
                v = String(min(max(pct, 30), 90))
            }
            let ok = self.writeSysctl("kern.ecfan_set", v)
            ZfanLogger.shared.log(ok ? .info : .error, category: "HW", "kern.ecfan_set \(v) -> \(ok ? "OK" : "FAIL")")
            if let cb = completion {
                DispatchQueue.main.async { cb(ok) }
            }
        }
    }

    func setFanAutoSync() {
        let ok = writeSysctl("kern.ecfan_set", "auto")
        ZfanLogger.shared.log(ok ? .info : .warn, category: "HW", "kern.ecfan_set auto (sync) -> \(ok ? "OK" : "FAIL")")
    }

    func setCPPCAsync(minPerf: Int, maxPerf: Int, epp: Int, completion: ((Bool, CPPCState) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let clampedEpp = min(max(epp, 0), 255)
            let payload = "\(minPerf):\(maxPerf):\(clampedEpp)"
            let ok = self.writeSysctl("kern.cppc_set", payload)
            ZfanLogger.shared.log(ok ? .info : .error, category: "HW", "kern.cppc_set \(payload) -> \(ok ? "OK" : "FAIL")")
            let st = self.readCPPC()
            if let cb = completion {
                DispatchQueue.main.async { cb(ok, st) }
            }
        }
    }

    func setECPowerLimitAsync(_ value: String, completion: ((Bool, ECPLState) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let ok = self.writeSysctl("kern.ecpl_set", value)
            ZfanLogger.shared.log(ok ? .info : .error, category: "HW", "kern.ecpl_set \(value) -> \(ok ? "OK" : "FAIL")")
            let st = self.readECPL()
            if let cb = completion {
                DispatchQueue.main.async { cb(ok, st) }
            }
        }
    }

    // MARK: NullMoth GPU Boost (nvmtl-boost)

    func readGPUBoostStatus() -> (available: Bool, enabled: Bool) {
        let fm = FileManager.default
        let daemon = "/Library/NullMoth/boost_daemon.sh"
        let conf = "/Library/NullMoth/gpuboost"
        guard fm.fileExists(atPath: daemon), fm.fileExists(atPath: conf) else {
            return (false, false)
        }
        let text = (try? String(contentsOfFile: conf, encoding: .utf8)) ?? ""
        let on = text.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == "gpuboost=1" }
        return (true, on)
    }

    func setGPUBoostAsync(_ enable: Bool, completion: ((Bool, Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let arg = enable ? "on" : "off"
            let helper = "/usr/local/bin/zfan-gpuboost"
            var ok = false
            if FileManager.default.isExecutableFile(atPath: helper) {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
                p.arguments = ["-n", helper, arg]
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = pipe
                do {
                    try p.run()
                    p.waitUntilExit()
                    ok = (p.terminationStatus == 0)
                } catch {
                    ok = false
                }
            }
            let (_, nowOn) = self.readGPUBoostStatus()
            ZfanLogger.shared.log(ok ? .info : .error, category: "GPUBoost", "set \(arg) -> \(ok ? "OK" : "FAIL") (state=\(nowOn ? "on" : "off"))")
            if let cb = completion {
                DispatchQueue.main.async { cb(ok, nowOn) }
            }
        }
    }

    // Legacy fallback if AMDRyzenCPUPowerManagement exists
    func hasLegacyAMDPM() -> Bool {
        if amdUC != 0 { return true }
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AMDRyzenCPUPowerManagement"))
        guard svc != 0 else { return false }
        var c: io_connect_t = 0
        if IOServiceOpen(svc, mach_task_self_, 0, &c) == KERN_SUCCESS { amdUC = c }
        IOObjectRelease(svc)
        return amdUC != 0
    }

    // MARK: Environment Self-Check

    func runSelfCheckAsync(completion: @escaping ([SelfCheckItem]) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let items = self.runSelfCheckSync()
            let passCnt = items.filter { $0.status == .pass }.count
            let warnCnt = items.filter { $0.status == .warn }.count
            let failCnt = items.filter { $0.status == .fail }.count
            ZfanLogger.shared.info("SelfCheck", "Completed: pass=\(passCnt), warn=\(warnCnt), fail=\(failCnt)")
            for it in items where it.status != .pass {
                ZfanLogger.shared.log(it.status == .fail ? .error : .warn, category: "SelfCheck", "\(it.title): \(it.detail)")
            }
            DispatchQueue.main.async {
                completion(items)
            }
        }
    }

    private func runSelfCheckSync() -> [SelfCheckItem] {
        var items: [SelfCheckItem] = []
        let fm = FileManager.default

        // 1. OS & CPU
        let cpuBrand = readSysctl("machdep.cpu.brand_string") ?? "Unknown CPU"
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let isAMD = cpuBrand.localizedCaseInsensitiveContains("AMD") || cpuBrand.localizedCaseInsensitiveContains("Ryzen")
        items.append(SelfCheckItem(
            id: "platform",
            title: "系统与处理器",
            status: isAMD ? .pass : .warn,
            detail: "\(cpuBrand) · macOS \(osVer)",
            hint: isAMD ? nil : "当前 CPU 非 AMD Ryzen，CPPC/RAPL 寄存器可能不适用"
        ))

        // 2. ECFanPMIO.kext loaded
        let kextOut = shell("/usr/bin/kmutil", ["showloaded", "--variant-suffix", "release"])
        let kextLine = kextOut.split(separator: "\n").first {
            $0.localizedCaseInsensitiveContains("ecfanpmio")
        }.map(String.init)
        if let line = kextLine {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            let ver = parts.first(where: { $0.hasPrefix("(") && $0.hasSuffix(")") }).map(String.init) ?? ""
            items.append(SelfCheckItem(
                id: "kext",
                title: "ECFanPMIO 内核驱动",
                status: .pass,
                detail: "已加载 local.ecfanpmio \(ver)",
                hint: nil
            ))
        } else if readSysctl("kern.ecfan") != nil {
            items.append(SelfCheckItem(
                id: "kext",
                title: "ECFanPMIO 内核驱动",
                status: .pass,
                detail: "sysctl 接口在线（kern.ecfan 可读）",
                hint: nil
            ))
        } else {
            items.append(SelfCheckItem(
                id: "kext",
                title: "ECFanPMIO 内核驱动",
                status: .fail,
                detail: "未检测到已加载的 ECFanPMIO.kext",
                hint: "请将 ECFanPMIO.kext 放入 EFI/OC/Kexts 并在 config.plist 启用后重启"
            ))
        }

        // 3. EC fan & temps
        if let raw = readSysctl("kern.ecfan") {
            let validTemp = !raw.contains("cpu=0 ")
            items.append(SelfCheckItem(
                id: "ecfan",
                title: "EC 传感器与风扇通信",
                status: validTemp ? .pass : .warn,
                detail: raw,
                hint: validTemp ? nil : "EC 温度读数为 0，请确认主板为 OMEN 8F06 且 EC 通信正常"
            ))
        } else {
            items.append(SelfCheckItem(
                id: "ecfan",
                title: "EC 传感器与风扇通信",
                status: .fail,
                detail: "kern.ecfan 不可读",
                hint: "依赖 ECFanPMIO.kext，驱动未加载时无法读取温度与控制风扇"
            ))
        }

        // 4. CPPC frequency cap
        let cppc = readCPPC()
        if cppc.supported {
            items.append(SelfCheckItem(
                id: "cppc",
                title: "CPU 频率上限 (CPPC)",
                status: .pass,
                detail: "范围 \(cppc.lowest)..\(cppc.highest)，当前 max=\(cppc.maxPerf) epp=\(cppc.epp)",
                hint: nil
            ))
        } else {
            items.append(SelfCheckItem(
                id: "cppc",
                title: "CPU 频率上限 (CPPC)",
                status: .fail,
                detail: "kern.cppc 不可用或不支持",
                hint: "需 ECFanPMIO.kext 0.2 及以上版本并在 BIOS 中启用 CPPC"
            ))
        }

        // 5. EC Power Limit
        let ecpl = readECPL()
        if ecpl.supported && ecpl.err == 0 {
            let plDesc = ecpl.isUnlimited ? "不限 (0xFE)" : "OSPL=\(ecpl.ospl)W / OSPT=\(ecpl.ospt)W"
            items.append(SelfCheckItem(
                id: "ecpl",
                title: "CPU 功耗墙 (EC 0x37/0x38)",
                status: .pass,
                detail: plDesc,
                hint: nil
            ))
        } else if ecpl.supported {
            items.append(SelfCheckItem(
                id: "ecpl",
                title: "CPU 功耗墙 (EC 0x37/0x38)",
                status: .warn,
                detail: "EC 读取返回 err=\(ecpl.err)",
                hint: "请稍后重试自检，或检查是否与其它 EC 工具并发访问"
            ))
        } else {
            items.append(SelfCheckItem(
                id: "ecpl",
                title: "CPU 功耗墙 (EC 0x37/0x38)",
                status: .fail,
                detail: "kern.ecpl 不可用",
                hint: "需 ECFanPMIO.kext 0.2 及以上版本"
            ))
        }

        // 6. Live CPU freq & power MSR
        let freqStr = readSysctl("kern.cpufreq")
        let powStr = readSysctl("kern.cpupower")
        if let f = freqStr.flatMap(Double.init), let w = powStr.flatMap(Double.init), f > 0 {
            items.append(SelfCheckItem(
                id: "msr",
                title: "CPU 实时频/功耗 (MSR)",
                status: .pass,
                detail: String(format: "%.2f GHz · %.1f W", f / 1000.0, w),
                hint: nil
            ))
        } else {
            items.append(SelfCheckItem(
                id: "msr",
                title: "CPU 实时频/功耗 (MSR)",
                status: .warn,
                detail: "freq=\(freqStr ?? "nil"), power=\(powStr ?? "nil")",
                hint: "APERF/RAPL 采样暂不可用，不影响风扇手动调节"
            ))
        }

        // 7. Persistence file
        let statePath = "/Users/Shared/zfan-state.plist"
        let stateExists = fm.fileExists(atPath: statePath)
        let sharedWritable = fm.isWritableFile(atPath: "/Users/Shared")
        if stateExists && sharedWritable {
            items.append(SelfCheckItem(
                id: "state",
                title: "配置持久化状态文件",
                status: .pass,
                detail: "/Users/Shared/zfan-state.plist 可读写",
                hint: nil
            ))
        } else {
            items.append(SelfCheckItem(
                id: "state",
                title: "配置持久化状态文件",
                status: .warn,
                detail: stateExists ? "文件存在但目录不可写" : "尚未生成 zfan-state.plist",
                hint: "调整任意模式或拉条后会自动生成，供开机守护脚本恢复参数"
            ))
        }

        // 8. Install path, LaunchAgent & optional CLI/boot daemon
        let appInApplications = Bundle.main.bundlePath.hasPrefix("/Applications/")
        let hasGlobalAgent = fm.fileExists(atPath: "/Library/LaunchAgents/com.local.fancontrol.plist")
        let hasUserAgent = fm.fileExists(atPath: NSHomeDirectory() + "/Library/LaunchAgents/com.local.fancontrol.plist")
        let hasBootScript = fm.fileExists(atPath: "/usr/local/bin/zfan-boot.sh")
        let hasFanCli = fm.fileExists(atPath: "/usr/local/bin/fan")
        var flags: [String] = []
        flags.append(appInApplications ? "App在/Applications" : "App未移入/Applications")
        flags.append((hasGlobalAgent || hasUserAgent) ? "登录自启已配置" : "登录自启未开启")
        if hasBootScript { flags.append("开机守护就绪") }
        if hasFanCli { flags.append("fan CLI就绪") }
        let envOK = appInApplications && (hasGlobalAgent || hasUserAgent)
        items.append(SelfCheckItem(
            id: "install",
            title: "安装位置与自启环境",
            status: envOK ? .pass : .warn,
            detail: flags.joined(separator: " · "),
            hint: envOK ? nil : (appInApplications ? "可在设置中勾选「登录自启」；可选运行 setup.sh 安装 CLI 与开机守护" : "建议将 Zfan.app 拖入「应用程序 (/Applications)」目录运行")
        ))

        // 9. NVRM GPU Clock & P-State Telemetry
        let gpuSample = nvrm.sample()
        if gpuSample.available {
            items.append(SelfCheckItem(
                id: "nvrm_clk",
                title: "GPU 实时频率与 P-State (NVRM)",
                status: .pass,
                detail: "核心 \(gpuSample.coreMHz) MHz · 显存 \(gpuSample.memMHz) MHz · 档位 \(gpuSample.pstateLabel)",
                hint: nil
            ))
        } else {
            items.append(SelfCheckItem(
                id: "nvrm_clk",
                title: "GPU 实时频率与 P-State (NVRM)",
                status: .warn,
                detail: "未连接 NVRM PMUMON 接口",
                hint: "仅 NullMoth NVIDIA 驱动支持实时读取 GPU 核心/显存频率"
            ))
        }

        // 10. NullMoth GPU Boost (optional)
        let (gbAvail, gbOn) = readGPUBoostStatus()
        let hasBoostHelper = fm.isExecutableFile(atPath: "/usr/local/bin/zfan-gpuboost")
        if gbAvail {
            items.append(SelfCheckItem(
                id: "gpuboost",
                title: "GPU 满频守护 (nvmtl-boost)",
                status: hasBoostHelper ? .pass : .warn,
                detail: "状态：\(gbOn ? "已开启 (gpuboost=1)" : "已关闭 (gpuboost=0)") · 免密助手\(hasBoostHelper ? "就绪" : "未安装")",
                hint: hasBoostHelper ? nil : "需安装 /usr/local/bin/zfan-gpuboost 以在 Zfan 内一键无弹窗切换"
            ))
        }

        return items
    }

    func runDiagnostics(completion: @escaping (String) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let checks = self.runSelfCheckSync()
            var report = "Zfan 3.0.0 Diagnostics Report\n"
            report += "Date: \(Date())\n"
            report += "CPU: \(self.readSysctl("machdep.cpu.brand_string") ?? "(unknown)")\n"
            report += "OS: macOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
            report += "\n=== Self-Check Summary ===\n"
            for item in checks {
                let tag: String
                switch item.status {
                case .pass: tag = "[PASS]"
                case .warn: tag = "[WARN]"
                case .fail: tag = "[FAIL]"
                }
                report += "\(tag) \(item.title): \(item.detail)\n"
                if let h = item.hint { report += "       Hint: \(h)\n" }
            }
            report += "\n=== Live Sysctls ===\n"
            report += "kern.ecfan:    \(self.readSysctl("kern.ecfan") ?? "(unavailable)")\n"
            report += "kern.cppc:     \(self.readSysctl("kern.cppc") ?? "(unavailable)")\n"
            report += "kern.ecpl:     \(self.readSysctl("kern.ecpl") ?? "(unavailable)")\n"
            report += "kern.cpufreq:  \(self.readSysctl("kern.cpufreq") ?? "(unavailable)")\n"
            report += "kern.cpupower: \(self.readSysctl("kern.cpupower") ?? "(unavailable)")\n"
            report += "\n=== Recent Logs ===\n"
            report += ZfanLogger.shared.recentTextSync(limit: 120) + "\n"
            report += "\n=== Loaded Kexts (filtered) ===\n"
            let kexts = self.shell("/usr/bin/kmutil", ["showloaded", "--variant-suffix", "release"])
                .split(separator: "\n")
                .filter { line in
                    let s = line.lowercased()
                    return s.contains("ecfan") || s.contains("lilu") || s.contains("virtualsmc") || s.contains("amd") || s.contains("acpi") || s.contains("nmx") || s.contains("nv")
                }
                .joined(separator: "\n")
            report += kexts + "\n"

            let df = DateFormatter()
            df.dateFormat = "yyyyMMdd-HHmmss"
            let path = NSHomeDirectory() + "/Desktop/Zfan-diagnostics-\(df.string(from: Date())).txt"
            try? report.write(toFile: path, atomically: true, encoding: .utf8)
            ZfanLogger.shared.info("Diagnostics", "Exported report to ~/Desktop/\(URL(fileURLWithPath: path).lastPathComponent)")
            DispatchQueue.main.async { completion(path) }
        }
    }

    private func shell(_ tool: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            p.waitUntilExit()
        } catch {
            return "(error)"
        }
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
