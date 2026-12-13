import SwiftUI
import AppKit
import Foundation

// ============================================================================
// Macos setup tool (v2.2.0) — HP OMEN 16 (Board 8F06) Native SwiftUI Assistant
// Co-maintained by @xiaoyizpast & @Game-5040 (MIT License)
// ============================================================================

struct CheckItem: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let ok: Bool
    let critical: Bool
}

struct DetectedOS: Identifiable, Decodable {
    var id: String { "\(os)-\(name)-\(source)" }
    let os: String
    let name: String
    let kind: String
    let source: String
    let uefi_path: String
    let needs_custom_entry: Bool
}

struct OSDetectResponse: Decodable {
    let detected: [DetectedOS]
}

struct DeployTask: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let author: String
    var selected: Bool
}

struct PitfallItem: Identifiable {
    let id = UUID()
    let badge: String
    let title: String
    let summary: String
}

enum SidebarTab: String, CaseIterable, Identifiable {
    case radar   = "体检与防踩坑"
    case multios = "多系统引导"
    case deploy  = "一键部署完善"
    case rescue  = "急救与回滚箱"
    case guide   = "避坑速查百科"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .radar:   return "stethoscope"
        case .multios: return "externaldrive.badge.checkmark"
        case .deploy:  return "wand.and.stars"
        case .rescue:  return "lifepreserver"
        case .guide:   return "book.pages"
        }
    }
}

final class SetupController: ObservableObject {
    @Published var selectedTab: SidebarTab = .radar
    @Published var osInfo = "检测中..."
    @Published var cpuInfo = ""
    @Published var modelInfo = ""
    @Published var checks: [CheckItem] = []
    @Published var detectedOSes: [DetectedOS] = []
    @Published var backups: [String] = []
    @Published var selectedBackup: String = ""
    @Published var isBusy = false
    @Published var statusLine = "就绪 — 所有 ESP 修改前均自动备份，且 100% 保留原有 Windows/Linux 引导与 AWDL"
    @Published var logText = ""
    @Published var tasks: [DeployTask] = [
        DeployTask(id: "efi-esp",    title: "升级本机 ESP 至最新 26.7.3 黄金 EFI", subtitle: "自动整盘备份 + 保留原有 Windows/Linux Misc.Entries、AWDL 网卡、UTBMap 与真实 SMBIOS + 自动全盘多系统扫描", author: "@xiaoyizpast & @Game-5040", selected: true),
        DeployTask(id: "sync-os",    title: "检测全盘操作系统并写入 OpenCore 引导项", subtitle: "自动扫描全部硬盘的 Windows (bootmgfw-orig/bootmgfw) 与 Ubuntu/Linux，派生精确 UEFI DevicePath 去重写入", author: "@xiaoyizpast", selected: true),
        DeployTask(id: "mic",        title: "安装内置双麦与 Siri 驱动 (ACP6x PDM)", subtitle: "ACPCapture.kext + ACPMicPlugin.driver，支持会议软件与 Siri", author: "@Game-5040", selected: true),
        DeployTask(id: "zfan",       title: "安装 Zfan 3.2.0 散热/功耗/频率/GPU 遥测中心", subtitle: "G-Helper 风格面板、多型号 RTX 50 自动识别、NVRM 免 root 频率、电池整机功耗、GPU Boost 电源联动、0% 空闲 CPU", author: "@xiaoyizpast", selected: true),
        DeployTask(id: "hidpi",      title: "解锁内屏 240Hz 真高刷与 Retina HiDPI 缩放", subtitle: "自动识别面板 EDID 解锁 1440×900..2048×1280 @ 240Hz 并关闭 Dock 放大掉帧", author: "@xiaoyizpast", selected: true),
        DeployTask(id: "brightness", title: "安装硬件背光重启记忆守护", subtitle: "重启或息屏唤醒后自动恢复上次亮度（零 fork 常驻守护，<0.1% CPU）", author: "@Game-5040", selected: true),
        DeployTask(id: "cam-caps",   title: "安装连续互通相机特效与无线桌上视角垫片", subtitle: "解锁人像/影室光特效与无线桌上视角（作用于当前登录用户）", author: "@Game-5040", selected: true),
        DeployTask(id: "audio-eq",   title: "安装扬声器 10 段系统级 EQ（可选）", subtitle: "BlackHole 2ch + CamillaDSP 10 段均衡器近似 DTS:X Ultra 听感", author: "@xiaoyizpast", selected: false),
        DeployTask(id: "fix-common", title: "执行一键防闪烁与防掉帧排障清理", subtitle: "清理 nvrm610.conf 实验参数、关闭 Dock 放大、写入蓝牙 NVRAM、刷新 coreaudiod", author: "@xiaoyizpast", selected: true),
    ]

    let pitfalls: [PitfallItem] = [
        PitfallItem(badge: "多系统", title: "升级 EFI 后 OpenCore 选单丢失 Windows / Linux 引导项", summary: "v2.2.0 已彻底修复：升级 ESP 前强制继承原有 Misc -> Entries / BlessOverride，并自动通过 IORegistry 派生精确 UEFI DevicePath 扫描全盘 Windows (bootmgfw-orig.efi / bootmgfw.efi) 与 Ubuntu/Fedora/Arch/Debian 等 Linux 引导器写入 OpenCore，绝不丢项、绝不套娃！"),
        PitfallItem(badge: "坑 1", title: "macOS 26 首次设置向导黑屏仅鼠标光标", summary: "无 NVIDIA 驱动时无法绘制设置向导。请进 Recovery 终端依次跑 RecoveryKit/finish-setup.sh（建临时账号进桌面装 NullMoth 3.4.1），加速生效后再跑 RecoveryKit/reset-to-setup.sh（v2 已修 dscl -14120 报错），完整保留驱动重进全新设置向导拿 UID 501。"),
        PitfallItem(badge: "坑 2", title: "Recovery 恢复界面没有原生 Wi-Fi 列表", summary: "苹果在线恢复底座早于 WTLWirelessNative 白名单。使用本工具导出桌面/U盘时已自动附带 RecoveryKit，在 Recovery 终端执行 bash /Volumes/<卷名>/RecoveryKit/WTLWireless/recovery-wifi.sh 即可联网安装 26.7.3。"),
        PitfallItem(badge: "坑 3", title: "装完 NullMoth 首启卡 RTC: Only single RAM bank", summary: "该行紧接 NVRM 接管 RTX 5060/5070，首次加载需耐心等满 2 分钟；确认 BIOS 已设独显直连 (Discrete)。若真卡死，可在 OpenCore 菜单选内置的 NullMothSafe.efi 急救恢复。"),
        PitfallItem(badge: "坑 4", title: "240Hz 全局掉帧 / Electron (Antigravity / VS Code) 闪烁 / Blender 闪退", summary: "切勿在 nvrm610.conf 开启 NVMTL_TILE_SHADING=1 或同步锁帧项，切勿在内屏 boot-args 开启 nvfbvrr=1；锁死固定 240Hz + 关闭 Dock 放大 + Zfan 3.2.0 即可彻底丝滑零闪烁（同时完整保留毛玻璃）。"),
        PitfallItem(badge: "坑 5", title: "台前调度 / 调度中心 0.35s 短动画掉帧", summary: "桌面静止时 GPU 跌至 P8 低频来不及拉频。启用 NullMoth nvmtl-boost 并在 Zfan 开启「插电自动满频、电池自动节能」即可彻底解决。"),
        PitfallItem(badge: "坑 6", title: "第三方 App 录内置麦克风无声", summary: "AMFI 宽松环境下系统不会自动弹窗请求麦克风权限。请打开 1401 → Tools → Microphone and camera → Allow an app... 授予浏览器/微信/会议软件 TCC 权限。"),
        PitfallItem(badge: "坑 7", title: "Windows + macOS 双系统时间差 8 小时", summary: "macOS 用 UTC 写硬件时钟而 Windows 默认用本地时间。在 Windows 端打开本仓库图形向导 → 工具箱标签页，点「一键修复双系统 8 小时时间差」即可。"),
        PitfallItem(badge: "坑 8", title: "插 USB 设备点关机后立刻自动重启", summary: "HP 8F06 上 macOS 不调用 ACPI _PTS；升级至本仓库 EFI 默认已集成 S5UsbKill.kext（IOKit PM 树钩子），彻底根治。"),
    ]

    let repoRoot: String
    let assistantScript: String
    let osDetectorScript: String

    init() {
        let fm = FileManager.default
        let embedded = (Bundle.main.resourcePath ?? "") + "/payload"
        let bundleURL = Bundle.main.bundleURL
        let repoCandidate = bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path
        if fm.fileExists(atPath: embedded + "/installer/macos/omen-8f06-assistant.sh") {
            self.repoRoot = embedded
        } else if fm.fileExists(atPath: repoCandidate + "/installer/macos/omen-8f06-assistant.sh") {
            self.repoRoot = repoCandidate
        } else {
            self.repoRoot = fm.currentDirectoryPath
        }
        self.assistantScript = self.repoRoot + "/installer/macos/omen-8f06-assistant.sh"
        self.osDetectorScript = self.repoRoot + "/installer/macos/detect-os-entries.py"
        refreshAll()
    }

    var warningCount: Int { checks.filter { !$0.ok }.count }
    var okCount: Int { checks.filter { $0.ok }.count }

    func shellOut(_ cmd: String) -> String {
        let p = Process()
        let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", cmd]
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            p.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        } catch {
            return ""
        }
    }

    func refreshAll() {
        DispatchQueue.global(qos: .userInitiated).async {
            let ver = self.shellOut("sw_vers -productVersion")
            let bld = self.shellOut("sw_vers -buildVersion")
            let cpu = self.shellOut("sysctl -n machdep.cpu.brand_string")
            let mdl = self.shellOut("sysctl -n hw.model")
            let loaded = self.shellOut("kmutil showloaded --list-only 2>/dev/null").lowercased()
            let bootArgs = self.shellOut("nvram boot-args 2>/dev/null")
            let nvconf = (try? String(contentsOfFile: "/Library/GPUBundles/nvmtl/nvrm610.conf", encoding: .utf8)) ?? ""
            let dockMag = self.shellOut("defaults read com.apple.dock magnification 2>/dev/null")
            let hasAwdl = self.shellOut("ifconfig awdl0 >/dev/null 2>&1 && echo 1 || echo 0") == "1"
            let hasMicHal = FileManager.default.fileExists(atPath: "/Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver")
            let hasZfan = FileManager.default.fileExists(atPath: "/Applications/Zfan.app")
            let zfanVer = hasZfan ? self.shellOut("defaults read /Applications/Zfan.app/Contents/Info CFBundleShortVersionString 2>/dev/null") : ""
            let hasHidpi = self.shellOut("ls /Library/Displays/Contents/Resources/Overrides/DisplayVendorID-*/DisplayProductID-* >/dev/null 2>&1 && echo 1 || echo 0") == "1"
            let hasBright = FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/com.local.brightness-early.plist")
            let hasCam = FileManager.default.fileExists(atPath: NSHomeDirectory() + "/Library/LaunchAgents/com.dsh.camera-caps.plist")
                || FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/com.dsh.camera-caps.plist")

            let hasBadNvConf = nvconf.contains("NVMTL_TILE_SHADING=1") || nvconf.contains("NVMTL_ASYNC_")
            let hasVrr = bootArgs.contains("nvfbvrr=1")
            let hasDockMag = (dockMag == "1" || dockMag.lowercased() == "true")

            let list: [CheckItem] = [
                CheckItem(title: "NullMoth NVIDIA 显卡驱动", detail: loaded.contains("nvrm") ? "已加载（Metal 加速就绪）" : "未检测到 NVRM，请先通过 1401 安装 3.4.1", ok: loaded.contains("nvrm"), critical: true),
                CheckItem(title: "图形配置防闪烁雷区 (nvrm610.conf)", detail: hasBadNvConf ? "检测到高危实验/同步参数！建议立即一键清理" : "干净（无已知导致掉帧/闪烁/Blender 闪退参数）", ok: !hasBadNvConf, critical: true),
                CheckItem(title: "内屏固定 240Hz 防闪烁 (boot-args)", detail: hasVrr ? "当前含 nvfbvrr=1，易引起 Electron 闪烁（升级 EFI 可移除）" : "已锁定固定 240Hz（无 VRR 冲突）", ok: !hasVrr, critical: true),
                CheckItem(title: "Dock 放大防掉帧设置", detail: hasDockMag ? "当前开启了 Dock 放大，240Hz HiDPI 下滑过易掉帧" : "已关闭 Dock 放大（高刷丝滑）", ok: !hasDockMag, critical: false),
                CheckItem(title: "MT7925 Wi-Fi 驱动 (WTLWireless)", detail: loaded.contains("wtlwireless") ? "已加载（升级 ESP 自动保护已有 AWDL 版本）" : "未加载，建议升级最新 EFI", ok: loaded.contains("wtlwireless"), critical: true),
                CheckItem(title: "连续互通蓝牙补丁栈", detail: (loaded.contains("legionbtfix") && loaded.contains("btledlfix") && loaded.contains("btrpafix")) ? "LegionBtFix + BtLeDlFix + BtRpaFix 全部就位" : "补丁未齐，升级 EFI 可自动补全", ok: loaded.contains("legionbtfix") && loaded.contains("btledlfix") && loaded.contains("btrpafix"), critical: false),
                CheckItem(title: "AirDrop 接口 (awdl0)", detail: hasAwdl ? "接口已启用" : "未启用（需含 AWDL PR #17 的 WTLWireless 构建）", ok: hasAwdl, critical: false),
                CheckItem(title: "内置双麦与 Siri (ACP6x PDM)", detail: (loaded.contains("acpcapture") && hasMicHal) ? "内核驱动与 HAL 插件均已就位" : "未安装完整", ok: loaded.contains("acpcapture") && hasMicHal, critical: false),
                CheckItem(title: "插 USB 关机断电修复 (S5UsbKill)", detail: loaded.contains("s5usbkill") ? "S5UsbKill.kext 已加载" : "未加载（升级最新 EFI 自动启用）", ok: loaded.contains("s5usbkill"), critical: false),
                CheckItem(title: "GPU 温度 SMC 传感器 (GPUTemp)", detail: loaded.contains("gputemp") ? "GPUTemp.kext 已加载 (TG0D/TG0P)" : "未加载（升级最新 EFI 自动启用）", ok: loaded.contains("gputemp"), critical: false),
                CheckItem(title: "Zfan 散热/功耗/GPU 遥测中心", detail: (hasZfan && loaded.contains("ecfanpmio")) ? "已安装 v\(zfanVer) + ECFanPMIO.kext" : "未安装完整", ok: hasZfan && loaded.contains("ecfanpmio"), critical: false),
                CheckItem(title: "内屏 240Hz Retina HiDPI 缩放", detail: hasHidpi ? "已安装 Apple Retina Display Override" : "未安装（默认仅 1280×800）", ok: hasHidpi, critical: false),
                CheckItem(title: "硬件背光重启记忆守护", detail: hasBright ? "已启用（零 fork 常驻守护）" : "未安装", ok: hasBright, critical: false),
                CheckItem(title: "连续互通相机特效垫片", detail: hasCam ? "已启用（支持人像特效与无线桌上视角）" : "未安装", ok: hasCam, critical: false),
            ]

            // Rootless Multi-OS pre-scan
            var osList: [DetectedOS] = []
            let escDet = self.osDetectorScript.replacingOccurrences(of: "'", with: "'\\''")
            let osJson = self.shellOut("python3 '\(escDet)' --scan --json 2>/dev/null")
            if let data = osJson.data(using: .utf8),
               let parsed = try? JSONDecoder().decode(OSDetectResponse.self, from: data) {
                osList = parsed.detected
            }

            let desktopPath = NSHomeDirectory() + "/Desktop"
            let files = (try? FileManager.default.contentsOfDirectory(atPath: desktopPath)) ?? []
            let bkList = files.filter { $0.hasPrefix("EFI-backup-") && $0.hasSuffix(".zip") }.sorted(by: >)

            DispatchQueue.main.async {
                self.osInfo = "macOS \(ver) (\(bld))"
                self.cpuInfo = cpu
                self.modelInfo = mdl
                self.checks = list
                self.detectedOSes = osList
                self.backups = bkList
                if self.selectedBackup.isEmpty || !bkList.contains(self.selectedBackup) {
                    self.selectedBackup = bkList.first ?? ""
                }
            }
        }
    }

    func runPrivilegedScript(args: [String], label: String, needsAdmin: Bool = true) {
        guard !isBusy else { return }
        isBusy = true
        statusLine = "正在执行：\(label)..."
        logText += "\n==> [\(label)]\n"

        DispatchQueue.global(qos: .userInitiated).async {
            let escapedScript = self.assistantScript.replacingOccurrences(of: "'", with: "'\\''")
            let escapedArgs = args.map { "'\($0.replacingOccurrences(of: "'", with: "'\\''"))'" }.joined(separator: " ")
            let shellCmd = "SUDO_USER='\(NSUserName())' bash '\(escapedScript)' \(escapedArgs)"

            var output = ""
            var exitCode: Int32 = 0

            if needsAdmin {
                let appleEscaped = shellCmd
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                let osa = Process()
                let pipe = Pipe()
                osa.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                osa.arguments = [
                    "-e", "with timeout of 600 seconds",
                    "-e", "do shell script \"\(appleEscaped)\" with administrator privileges",
                    "-e", "end timeout"
                ]
                osa.standardOutput = pipe
                osa.standardError = pipe
                do {
                    try osa.run()
                    osa.waitUntilExit()
                    exitCode = osa.terminationStatus
                    output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                } catch {
                    exitCode = 1
                    output = "启动授权失败：\(error.localizedDescription)"
                }
            } else {
                let p = Process()
                let pipe = Pipe()
                p.executableURL = URL(fileURLWithPath: "/bin/bash")
                p.arguments = ["-c", shellCmd]
                p.standardOutput = pipe
                p.standardError = pipe
                do {
                    try p.run()
                    p.waitUntilExit()
                    exitCode = p.terminationStatus
                    output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                } catch {
                    exitCode = 1
                    output = "执行失败：\(error.localizedDescription)"
                }
            }

            DispatchQueue.main.async {
                self.logText += output.isEmpty ? "(完成)\n" : output + "\n"
                self.isBusy = false
                if exitCode == 0 {
                    self.statusLine = "✅ 完成：\(label)（如更新了 EFI 或驱动请重启生效）"
                } else {
                    self.statusLine = "⚠️ 未完成或已取消：\(label)"
                }
                self.refreshAll()
            }
        }
    }

    func runSelectedBatch() {
        let ids = tasks.filter { $0.selected }.map { $0.id }
        guard !ids.isEmpty else {
            statusLine = "请至少勾选一项要执行的任务"
            return
        }
        runPrivilegedScript(args: ["--run-batch"] + ids, label: "一键执行 \(ids.count) 项完善任务", needsAdmin: true)
    }

    func openPath(_ rel: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: repoRoot + "/" + rel))
    }
}

struct ContentView: View {
    @StateObject private var ctrl = SetupController()

    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Macos setup tool")
                        .font(.system(size: 16, weight: .bold))
                    Text("HP OMEN 16 (8F06) · 26.7.3")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.top, 16)
                .padding(.bottom, 10)

                ForEach(SidebarTab.allCases) { tab in
                    Button(action: { ctrl.selectedTab = tab }) {
                        HStack(spacing: 9) {
                            Image(systemName: tab.icon)
                                .frame(width: 18)
                            Text(tab.rawValue)
                                .font(.system(size: 13, weight: ctrl.selectedTab == tab ? .semibold : .regular))
                            Spacer()
                            if tab == .radar && ctrl.warningCount > 0 {
                                Text("\(ctrl.warningCount)")
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.2))
                                    .foregroundColor(.orange)
                                    .cornerRadius(8)
                            } else if tab == .multios && !ctrl.detectedOSes.isEmpty {
                                Text("\(ctrl.detectedOSes.count)")
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.blue.opacity(0.18))
                                    .foregroundColor(.blue)
                                    .cornerRadius(8)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(ctrl.selectedTab == tab ? Color.accentColor.opacity(0.16) : Color.clear)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8)
                }

                Spacer()

                VStack(alignment: .leading, spacing: 4) {
                    Text("联合维护")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                    Text("@xiaoyizpast & @Game-5040")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    Text("MIT License · v2.2.0")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary.opacity(0.8))
                }
                .padding(14)
            }
            .frame(width: 200)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            // Main Content + Live Log Console
            VStack(spacing: 0) {
                Group {
                    switch ctrl.selectedTab {
                    case .radar:   radarView
                    case .multios: multiOSView
                    case .deploy:  deployView
                    case .rescue:  rescueView
                    case .guide:   guideView
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        if ctrl.isBusy {
                            ProgressView().scaleEffect(0.65).frame(width: 16, height: 16)
                        }
                        Text(ctrl.statusLine)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Button("清空日志") { ctrl.logText = "" }
                            .font(.system(size: 11))
                            .disabled(ctrl.logText.isEmpty)
                    }
                    ScrollView {
                        Text(ctrl.logText.isEmpty ? "操作日志将实时显示在此处..." : ctrl.logText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(ctrl.logText.isEmpty ? .secondary : .primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 92)
                    .padding(6)
                    .background(Color(NSColor.textBackgroundColor))
                    .cornerRadius(6)
                }
                .padding(12)
                .background(Color(NSColor.windowBackgroundColor))
            }
        }
        .frame(minWidth: 900, minHeight: 640)
    }

    var radarView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("全系统体检与防踩坑雷达")
                        .font(.system(size: 17, weight: .bold))
                    Text("\(ctrl.osInfo)  ·  \(ctrl.modelInfo)  ·  \(ctrl.cpuInfo)")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: { ctrl.refreshAll() }) {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                }
                .disabled(ctrl.isBusy)
            }

            HStack(spacing: 10) {
                summaryCard(title: "已就绪项", value: "\(ctrl.okCount)", color: .green)
                summaryCard(title: "待完善 / 风险项", value: "\(ctrl.warningCount)", color: ctrl.warningCount > 0 ? .orange : .green)
                summaryCard(title: "已检出系统", value: "\(ctrl.detectedOSes.count)", color: .blue)
                Spacer()
                Button("🩺 一键清闪烁与掉帧雷区") {
                    ctrl.runPrivilegedScript(args: ["--fix-common"], label: "清理闪烁/掉帧雷区与刷新音频", needsAdmin: true)
                }
                .disabled(ctrl.isBusy)
                Button("🚀 去一键满血完善") {
                    ctrl.selectedTab = .deploy
                }
                .buttonStyle(.borderedProminent)
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(ctrl.checks) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.ok ? "checkmark.circle.fill" : (item.critical ? "exclamationmark.triangle.fill" : "info.circle.fill"))
                                .foregroundColor(item.ok ? .green : (item.critical ? .red : .orange))
                                .font(.system(size: 15))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.system(size: 12.5, weight: .semibold))
                                Text(item.detail).font(.system(size: 11)).foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(8)
                    }
                }
            }
        }
        .padding(16)
    }

    var multiOSView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("全盘多操作系统检测与 OpenCore 引导管理")
                        .font(.system(size: 17, weight: .bold))
                    Text("通过 macOS IORegistry 精确推导 NVMe/SATA + GPT 分区 UEFI DevicePath，自动识别 Windows（优先 bootmgfw-orig.efi）与 Ubuntu/Linux 并去重写入 OpenCore。")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(action: { ctrl.refreshAll() }) {
                    Label("刷新检测", systemImage: "arrow.clockwise")
                }
                .disabled(ctrl.isBusy)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(ctrl.detectedOSes) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: osIconName(item.kind))
                                .font(.system(size: 20))
                                .foregroundColor(osIconColor(item.kind))
                                .frame(width: 28, height: 28)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(item.name).font(.system(size: 13, weight: .semibold))
                                    Spacer()
                                    Text(item.needs_custom_entry ? "自动写入 OC Misc.Entries" : "OC 原生自动识别")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background((item.needs_custom_entry ? Color.blue : Color.green).opacity(0.15))
                                        .foregroundColor(item.needs_custom_entry ? .blue : .green)
                                        .cornerRadius(6)
                                }
                                Text("位置：\(item.source)")
                                    .font(.system(size: 11)).foregroundColor(.secondary)
                                Text(item.uefi_path)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(11)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(8)
                    }
                }
            }

            GroupBox("防套娃与双系统保护机制") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("• 自动校验 bootmgfw 文件大小与内容，绝不把 OpenCore 占位文件误识别为 Windows 导致菜单套娃。")
                    Text("• 自动写入 EFI/Microsoft/Boot/.contentVisibility = Disabled，并清理重复的 BlessOverride 消除灰盘 NO NAME。")
                    Text("• 写入前自动备份当前 config.plist 到桌面，且 100% 保留你已有的其他自定义 Misc -> Entries。")
                }
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            HStack {
                Spacer()
                Button(action: {
                    ctrl.runPrivilegedScript(args: ["--sync-os-entries"], label: "扫描全部 ESP 并将 Windows/Linux 写入 OpenCore", needsAdmin: true)
                }) {
                    Label("扫描全部 ESP 并一键添加到 OpenCore", systemImage: "plus.circle.fill")
                        .padding(.horizontal, 10)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(ctrl.isBusy)
            }
        }
        .padding(16)
    }

    var deployView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("一键 EFI 升级与系统满血配置")
                    .font(.system(size: 17, weight: .bold))
                Text("写入 ESP 前自动整盘备份到桌面，强制保留原有 Windows/Linux 引导项、AWDL 版网卡、UTBMap 与真实序列号。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }

            ScrollView {
                VStack(spacing: 7) {
                    ForEach($ctrl.tasks) { $task in
                        HStack(alignment: .top, spacing: 10) {
                            Toggle("", isOn: $task.selected)
                                .labelsHidden()
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(task.title).font(.system(size: 12.5, weight: .semibold))
                                    Spacer()
                                    Text(task.author)
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                }
                                Text(task.subtitle).font(.system(size: 11)).foregroundColor(.secondary)
                            }
                        }
                        .padding(10)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(8)
                    }
                }
            }

            HStack {
                Button("全选推荐") {
                    for i in ctrl.tasks.indices { ctrl.tasks[i].selected = (ctrl.tasks[i].id != "audio-eq") }
                }
                Button("清空勾选") {
                    for i in ctrl.tasks.indices { ctrl.tasks[i].selected = false }
                }
                Spacer()
                Button(action: { ctrl.runSelectedBatch() }) {
                    Label("开始执行已选项目", systemImage: "play.fill")
                        .padding(.horizontal, 10)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(ctrl.isBusy)
            }
        }
        .padding(16)
    }

    var rescueView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("装机防踩坑急救与回滚箱")
                    .font(.system(size: 17, weight: .bold))

                GroupBox("📦 1. 零风险导出完整 EFI + Recovery 急救包到桌面") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("不触碰任何硬盘分区，在桌面生成 OMEN-8F06-EFI/（内含 26.7.3 全量驱动、NullMothSafe.efi 急救工具，以及 RecoveryKit 联网/绕过黑屏设置向导脚本）。")
                            .font(.system(size: 11.5)).foregroundColor(.secondary)
                        HStack {
                            Button("导出完整 EFI + RecoveryKit 到桌面") {
                                ctrl.runPrivilegedScript(args: ["--efi-desktop"], label: "导出完整 EFI + RecoveryKit 到桌面", needsAdmin: false)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(ctrl.isBusy)
                            Button("打开 RecoveryKit 说明书") {
                                ctrl.openPath("installer/recovery-kit/README.md")
                            }
                        }
                    }
                    .padding(6)
                }

                GroupBox("⏪ 2. 从桌面备份一键无损还原内置 ESP") {
                    VStack(alignment: .leading, spacing: 8) {
                        if ctrl.backups.isEmpty {
                            Text("桌面暂未发现 EFI-backup-*.zip 备份文件（每次通过本工具更新 ESP 前都会自动生成备份）。")
                                .font(.system(size: 11.5)).foregroundColor(.secondary)
                        } else {
                            HStack {
                                Picker("选择备份包：", selection: $ctrl.selectedBackup) {
                                    ForEach(ctrl.backups, id: \.self) { name in
                                        Text(name).tag(name)
                                    }
                                }
                                .frame(maxWidth: 380)
                                Button("一键还原所选备份") {
                                    let full = NSHomeDirectory() + "/Desktop/" + ctrl.selectedBackup
                                    ctrl.runPrivilegedScript(args: ["--rollback-file", full], label: "还原 ESP 备份 \(ctrl.selectedBackup)", needsAdmin: true)
                                }
                                .disabled(ctrl.isBusy || ctrl.selectedBackup.isEmpty)
                            }
                        }
                    }
                    .padding(6)
                }

                GroupBox("🔧 3. 排障与快捷入口") {
                    HStack(spacing: 10) {
                        Button("切换开机跑码 (-v)") {
                            ctrl.runPrivilegedScript(args: ["--run-batch", "verbose"], label: "切换 OpenCore 启动跑码 (-v)", needsAdmin: true)
                        }
                        .disabled(ctrl.isBusy)
                        Button("查看 9 大装机踩坑文档") {
                            ctrl.openPath("docs/INSTALL-PITFALLS-26.md")
                        }
                        Button("查看 240Hz 防掉帧指南") {
                            ctrl.openPath("docs/DISPLAY-SMOOTHNESS-240HZ.md")
                        }
                        Button("查看方案归属表 CREDITS") {
                            ctrl.openPath("CREDITS.md")
                        }
                    }
                    .padding(6)
                }
            }
            .padding(16)
        }
    }

    var guideView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("HP OMEN 16 (8F06) · macOS 26.7.3 避坑速查卡")
                .font(.system(size: 17, weight: .bold))
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(ctrl.pitfalls) { p in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(p.badge)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.16))
                                    .foregroundColor(.accentColor)
                                    .cornerRadius(5)
                                Text(p.title).font(.system(size: 13, weight: .semibold))
                            }
                            Text(p.summary)
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(8)
                    }
                }
            }
        }
        .padding(16)
    }

    func osIconName(_ kind: String) -> String {
        if kind.hasPrefix("macos")   { return "desktopcomputer" }
        if kind.hasPrefix("windows") { return "window.ceiling" }
        return "terminal"
    }

    func osIconColor(_ kind: String) -> Color {
        if kind.hasPrefix("macos")   { return .green }
        if kind.hasPrefix("windows") { return .blue }
        return .orange
    }

    func summaryCard(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5)).foregroundColor(.secondary)
            Text(value).font(.system(size: 20, weight: .bold)).foregroundColor(color)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
    }
}

@main
struct OMENSetupMainApp: App {
    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
    var body: some Scene {
        WindowGroup("Macos setup tool — HP OMEN 16 (8F06)") {
            ContentView()
        }
        .windowResizability(.contentMinSize)
    }
}
