import SwiftUI
import AppKit

// MARK: - Main G-Helper Style Root View (Single-Glance, Zero Hidden Scroll!)

struct ZfanRootView: View {
    @ObservedObject var store: ZfanStore
    var onTogglePin: () -> Void
    var onQuit: () -> Void

    enum DrawerTab: String, Equatable {
        case none
        case charts
        case selfCheck
        case settings
    }

    @State private var drawer: DrawerTab = .none
    @State private var showInlineLogViewer: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)

            Divider().opacity(0.35)

            VStack(spacing: 8) {
                telemetryGrid
                modeSelectorCard
                cpuTuningCard
                fanControlCard
                smartFooterBar

                if drawer == .charts {
                    chartsDrawer
                        .transition(.opacity)
                } else if drawer == .selfCheck {
                    selfCheckDrawer
                        .transition(.opacity)
                } else if drawer == .settings {
                    settingsDrawer
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            if let toast = store.statusToast {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 11))
                    Text(toast)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .background(Color.accentColor.opacity(0.14))
                .transition(.opacity)
            }
        }
        .frame(width: 464)
        .fixedSize(horizontal: true, vertical: true)
        .background(VisualEffectBlur())
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 9) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            }

            VStack(alignment: .leading, spacing: 0.5) {
                HStack(spacing: 5) {
                    Text("Zfan")
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    Text("3.2.0")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.accentColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.15))
                        .clipShape(Capsule())
                }
                Text("OMEN 16 (\(store.snap.gpuInfo.boardId)) · \(store.snap.cpuShortName) · \(store.snap.gpuInfo.shortName)")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if store.gpuBoostAvailable {
                Button {
                    store.toggleGPUBoost()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: store.gpuBoostOn ? "flame.fill" : "bolt.slash")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(store.gpuBoostOn ? "GPU满频" : "GPU节能")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(store.gpuBoostOn ? .white : .secondary)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3.5)
                    .background(
                        store.gpuBoostOn
                        ? AnyShapeStyle(LinearGradient(colors: [.orange, .red.opacity(0.85)], startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(Color.primary.opacity(0.06))
                    )
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(store.gpuBoostBusy)
                .help(store.gpuBoostOn
                      ? "点击关闭 NullMoth GPU 满频（电源联动：\(store.gpuBoostAutoPower ? "开" : "关")）"
                      : "点击开启 NullMoth GPU 满频以消除 240Hz/台前调度动画掉帧（电源联动：\(store.gpuBoostAutoPower ? "开" : "关")）")
            }

            HStack(spacing: 4) {
                Image(systemName: store.snap.onAC ? "bolt.fill" : "battery.75")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(store.snap.onAC ? .green : .orange)
                Text(store.snap.onAC
                     ? (store.snap.batteryPct >= 0 ? "AC \(store.snap.batteryPct)%" : "AC")
                     : (store.snap.batteryPct >= 0 ? "\(store.snap.batteryPct)%" : "电池"))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.06))
            .clipShape(Capsule())

            Button(action: onTogglePin) {
                Image(systemName: store.isPinnedWindow ? "pin.fill" : "pin")
                    .font(.system(size: 11.5))
                    .foregroundColor(store.isPinnedWindow ? .accentColor : .secondary)
                    .frame(width: 24, height: 24)
                    .background(store.isPinnedWindow ? Color.accentColor.opacity(0.16) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(store.isPinnedWindow ? "停靠回菜单栏弹窗" : "固定为独立悬浮窗")

            Button(action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("退出 Zfan")
        }
    }

    // MARK: - Live Detailed Telemetry Grid (2x2 High-Density Cards)

    private var telemetryGrid: some View {
        let s = store.snap
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                // 1. CPU: Temp + Live Frequency + Live Package Power + Active Cap
                DetailedMetricCard(
                    icon: "cpu",
                    title: "CPU · \(s.cpuShortName)",
                    badgeText: s.cpuWatts > 0 ? String(format: "%.1f W", s.cpuWatts) : "-- W",
                    badgeColor: .indigo,
                    primary: s.ecOK ? "\(s.cpuTemp)°C" : "--",
                    primaryColor: tempColor(s.cpuTemp),
                    secondaryHeadline: s.cpuMHz > 0 ? String(format: "%.2f GHz", s.cpuMHz / 1000.0) : "-- GHz",
                    detailLeft: s.cppc.supported ? "上限 \(store.targetFreqLabel)" : "CPPC 未就绪",
                    detailRight: "墙 \(store.targetPowerLabel)"
                )

                // 2. GPU: Auto-detected RTX 5060 / 5070 / 5070 Ti / 5080 + Temp + Live Core Clock (NVRM) + P-State + VRAM
                DetailedMetricCard(
                    icon: "display",
                    title: "GPU · \(s.gpuInfo.shortName)",
                    badgeText: s.nvrmOK ? "\(s.gpuPStateLabel) · \(s.gpuUtil)%" : "\(s.gpuUtil)%",
                    badgeColor: s.gpuPState == 0 ? .orange : .cyan,
                    primary: s.gpuTemp > 0 ? "\(s.gpuTemp)°C" : "--",
                    primaryColor: tempColor(s.gpuTemp),
                    secondaryHeadline: s.gpuCoreMHz > 0 ? "\(s.gpuCoreMHz) MHz" : "-- MHz",
                    detailLeft: gpuVramDetailLabel(s),
                    detailRight: gpuPowerShortLabel(s)
                )
                .help("\(s.gpuInfo.fullName)\nPCI: \(s.gpuInfo.pciIdString) · 核心: \(s.gpuInfo.chip) · 显存: \(s.gpuInfo.vramTotalGBString)\n官方 TGP 档位: \(s.gpuInfo.tgpRange) · 温度来源: \(s.gpuTempSource)")
            }

            HStack(spacing: 6) {
                // 3. System / Total Power & Battery Electrical Telemetry
                DetailedMetricCard(
                    icon: s.onAC ? "bolt.fill" : "battery.75",
                    title: s.onAC ? "整机功耗 · AC" : "整机功耗 · 电池实测",
                    badgeText: powerCardBadge(s),
                    badgeColor: s.onAC ? .green : .orange,
                    primary: powerCardPrimary(s),
                    primaryColor: s.systemTotalWatts != nil ? .orange : .primary,
                    secondaryHeadline: powerCardSecondary(s),
                    detailLeft: powerCardDetailLeft(s),
                    detailRight: s.batteryVoltageV > 0 ? String(format: "%.2fV", s.batteryVoltageV) : "--V"
                )

                // 4. Dual Fans + System Memory & Load
                DetailedMetricCard(
                    icon: "fanblades.fill",
                    title: "双风扇 · 系统",
                    badgeText: s.fanManual ? "手动" : "自动",
                    badgeColor: s.fanManual ? .cyan : .green,
                    primary: s.ecOK ? "\(s.fan1)" : "--",
                    primaryColor: .cyan,
                    secondaryHeadline: s.ecOK ? "/ \(s.fan2) RPM" : "未连接",
                    detailLeft: String(format: "内存 %.1f/%.0fG", s.memUsedGB, s.memTotalGB),
                    detailRight: String(format: "负载 %.1f", s.load1)
                )
            }
        }
    }

    private func gpuVramDetailLabel(_ s: TelemetrySnapshot) -> String {
        let usedG = s.vramUsedMB / 1024.0
        let totalG = (s.vramTotalMB / 1024.0).rounded()
        let vramStr = totalG >= 1 ? String(format: "%.1f/%.0fG", usedG, totalG) : String(format: "%.1fG", usedG)
        return s.gpuMemMHz > 0 ? "\(s.gpuMemMHz)M · \(vramStr)" : "显存 \(vramStr)"
    }

    private func gpuPowerShortLabel(_ s: TelemetrySnapshot) -> String {
        if let other = s.otherPlatformWatts {
            return String(format: "余≈%.0fW", other)
        }
        return s.gpuInfo.chip.isEmpty ? "功耗 N/A" : s.gpuInfo.chip
    }

    private func powerCardBadge(_ s: TelemetrySnapshot) -> String {
        if let sysW = s.systemTotalWatts {
            return String(format: "CPU %.0f%%", s.cpuWatts > 0 && sysW > 0 ? min(100, s.cpuWatts / sysW * 100) : 0)
        }
        if let chgW = s.chargeWatts {
            return String(format: "充 +%.1fW", chgW)
        }
        return s.onAC ? "AC 满电" : "放电中"
    }

    private func powerCardPrimary(_ s: TelemetrySnapshot) -> String {
        if let sysW = s.systemTotalWatts {
            return String(format: "%.1fW", sysW)
        }
        if s.cpuWatts > 0 {
            return String(format: "%.1fW+", s.cpuWatts)
        }
        return "--"
    }

    private func powerCardSecondary(_ s: TelemetrySnapshot) -> String {
        if let other = s.otherPlatformWatts {
            return String(format: "CPU %.0f + 余 %.0fW", s.cpuWatts, other)
        }
        if s.onAC {
            return "仅CPU实测"
        }
        return String(format: "%.2fA", abs(s.batteryCurrentA))
    }

    private func powerCardDetailLeft(_ s: TelemetrySnapshot) -> String {
        if let sysW = s.systemTotalWatts {
            return String(format: "电池放电 %.2fA (%.1fW)", abs(s.batteryCurrentA), sysW)
        }
        if let chgW = s.chargeWatts {
            return String(format: "充电 %.2fA (+%.1fW) · 墙插无传感器", s.batteryCurrentA, chgW)
        }
        return "\(s.gpuInfo.boardId)插电无总表 · 拔电实测整机"
    }

    private func tempColor(_ temp: Int) -> Color {
        if temp <= 0 { return .secondary }
        if temp < 65 { return .green }
        if temp < 82 { return .orange }
        return .red
    }

    // MARK: - G-Helper Mode Selector Bar

    private var modeSelectorCard: some View {
        CardContainer(padding: 9) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("性能模式", systemImage: "bolt.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    if store.batteryEcoEngaged {
                        badge("电池省电中", color: .green)
                    } else if store.activeMode == .custom {
                        badge("自定义", color: .purple)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(PerformanceMode.quickModes) { mode in
                        let isSelected = (store.activeMode == mode)
                        Button {
                            store.selectMode(mode)
                        } label: {
                            VStack(spacing: 2.5) {
                                Image(systemName: mode.symbol)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(isSelected ? .white : mode.tint)
                                Text(mode.title)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(isSelected ? .white : .primary)
                                Text(mode.subtitle)
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundColor(isSelected ? .white.opacity(0.88) : .secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected
                                          ? LinearGradient(colors: [mode.tint, mode.tint.opacity(0.78)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                                          : LinearGradient(colors: [Color.primary.opacity(0.055), Color.primary.opacity(0.035)],
                                                           startPoint: .top, endPoint: .bottom))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(isSelected ? mode.tint.opacity(0.9) : Color.primary.opacity(0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - CPU Frequency & Power Sliders Card (Compact, High Precision)

    private var cpuTuningCard: some View {
        CardContainer(padding: 9) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label("CPU 频率与功耗调节", systemImage: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    if !store.snap.cppc.supported {
                        Text("需 ECFanPMIO 0.2")
                            .font(.system(size: 9.5))
                            .foregroundColor(.orange)
                    }
                }

                // 1. CPU Frequency Cap Slider (CPPC)
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text("频率上限")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(width: 58, alignment: .leading)
                        Slider(
                            value: $store.cppcMaxPerf,
                            in: Double(store.cppcLowest)...Double(store.cppcHighest),
                            step: 1,
                            onEditingChanged: { if !$0 { store.scheduleCPPCApply() } }
                        )
                        .tint(store.isFreqUnlimited ? .orange : .cyan)
                        .controlSize(.small)
                        .disabled(!store.snap.cppc.supported)
                        .onChange(of: store.cppcMaxPerf) { _ in store.scheduleCPPCApply() }

                        Text(store.targetFreqLabel)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(store.isFreqUnlimited ? .orange : .cyan)
                            .frame(width: 76, alignment: .trailing)

                        Button("满血") { store.resetFreqUnlimited() }
                            .font(.system(size: 9.5, weight: .semibold))
                            .buttonStyle(.plain)
                            .foregroundColor(store.isFreqUnlimited ? .secondary : .accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(Capsule())
                            .disabled(store.isFreqUnlimited)
                    }
                }

                // 2. CPU Power Limit Slider (EC 0x37/0x38)
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text("功耗墙")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(width: 58, alignment: .leading)
                        Slider(
                            value: $store.powerLimitWatts,
                            in: 15...85,
                            step: 1,
                            onEditingChanged: { if !$0 { store.schedulePowerApply() } }
                        )
                        .tint(.blue)
                        .controlSize(.small)
                        .disabled(!store.snap.ecpl.supported || store.powerUnlimited)
                        .opacity(store.powerUnlimited ? 0.45 : 1.0)
                        .onChange(of: store.powerLimitWatts) { _ in
                            if !store.powerUnlimited { store.schedulePowerApply() }
                        }

                        Text(store.powerUnlimited ? "不限" : "\(Int(store.powerLimitWatts.rounded())) W")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(store.powerUnlimited ? .orange : .blue)
                            .frame(width: 76, alignment: .trailing)

                        Button {
                            store.powerUnlimited.toggle()
                            store.schedulePowerApply()
                        } label: {
                            Text("不限")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(store.powerUnlimited ? .white : .secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(store.powerUnlimited ? Color.orange : Color.primary.opacity(0.06))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 3. EPP Slider
                HStack(spacing: 6) {
                    Text("加速偏好")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 58, alignment: .leading)
                    Slider(
                        value: $store.eppValue,
                        in: 0...255,
                        step: 1,
                        onEditingChanged: { if !$0 { store.scheduleCPPCApply() } }
                    )
                    .tint(.indigo)
                    .controlSize(.small)
                    .disabled(!store.snap.cppc.supported)
                    .onChange(of: store.eppValue) { _ in store.scheduleCPPCApply() }

                    Text(store.eppSemanticLabel)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.primary)
                        .frame(width: 116, alignment: .trailing)
                }
            }
        }
    }

    // MARK: - Fan Control & Interactive Curve Card (Always Visible!)

    private var fanControlCard: some View {
        CardContainer(padding: 9) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("散热风扇调节", systemImage: "fanblades.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.fanMode },
                        set: { store.setFanMode($0) }
                    )) {
                        Text("自动").tag(FanControlMode.auto)
                        Text("手动拉条").tag(FanControlMode.fixed)
                        Text("温控曲线").tag(FanControlMode.curve)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 224)
                }

                if store.fanMode == .auto {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 10.5))
                        Text("EC 自动控速")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("快捷定速:")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                        ForEach([("45%", 45), ("65%", 65), ("85%", 85)], id: \.1) { title, pct in
                            Button(title) {
                                store.fixedFanPct = Double(pct)
                                store.scheduleFixedFanApply()
                            }
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.primary.opacity(0.07))
                            .clipShape(Capsule())
                        }
                    }
                } else if store.fanMode == .fixed {
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Text("目标转速")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                                .frame(width: 58, alignment: .leading)
                            Slider(
                                value: $store.fixedFanPct,
                                in: 30...90,
                                step: 1,
                                onEditingChanged: { if !$0 { store.scheduleFixedFanApply() } }
                            )
                            .tint(.cyan)
                            .controlSize(.small)
                            .onChange(of: store.fixedFanPct) { _ in store.scheduleFixedFanApply() }

                            Text("\(Int(store.fixedFanPct.rounded()))%")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.cyan)
                                .frame(width: 34, alignment: .trailing)
                            Text("≈\(Int((store.fixedFanPct * 55.0).rounded()))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                        HStack(spacing: 6) {
                            ForEach([35, 50, 65, 80, 90], id: \.self) { pct in
                                Button("\(pct)%") {
                                    store.fixedFanPct = Double(pct)
                                    store.scheduleFixedFanApply()
                                }
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .buttonStyle(.plain)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Int(store.fixedFanPct.rounded()) == pct
                                            ? Color.cyan.opacity(0.24)
                                            : Color.primary.opacity(0.06))
                                .clipShape(Capsule())
                            }
                            Spacer()
                            Text("实测 \(store.snap.fan1)/\(store.snap.fan2)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    VStack(spacing: 5) {
                        HStack {
                            Text("拖动 4 个节点（CPU \(store.snap.cpuTemp)° / GPU \(store.snap.gpuTemp)° → \(store.evaluateCurve(temp: store.effectiveThermalTemp))%）")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("重置") {
                                store.resetDefaultCurve()
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .buttonStyle(.plain)
                            .foregroundColor(.accentColor)
                        }
                        InteractiveFanCurveView(
                            points: store.curvePoints,
                            currentTemp: store.effectiveThermalTemp,
                            targetPct: Double(store.evaluateCurve(temp: store.effectiveThermalTemp)),
                            onDrag: { idx, t, s in
                                store.updateCurvePoint(index: idx, temp: t, speed: s)
                            },
                            onDragEnd: {
                                store.applyFanToHardware()
                            }
                        )
                        .frame(height: 126)
                    }
                }
            }
        }
    }

    // MARK: - Compact Bottom Bar

    private var smartFooterBar: some View {
        HStack(spacing: 8) {
            Toggle(isOn: Binding(
                get: { store.batteryAutoEco },
                set: { store.setBatteryAutoEco($0) }
            )) {
                HStack(spacing: 4) {
                    Image(systemName: "battery.100.bolt")
                        .foregroundColor(.green)
                        .font(.system(size: 11))
                    Text("拔电省电")
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .toggleStyle(.switch)
            .controlSize(.mini)

            Spacer()

            drawerButton(title: "趋势图", symbol: "chart.xyaxis.line", tab: .charts)
            drawerButton(title: "环境自检", symbol: "checkmark.shield", tab: .selfCheck)
            drawerButton(title: "设置", symbol: "gearshape.fill", tab: .settings)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
    }

    private func drawerButton(title: String, symbol: String, tab: DrawerTab) -> some View {
        let active = (drawer == tab)
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                drawer = active ? .none : tab
            }
            if !active && tab == .selfCheck && store.selfCheckItems.isEmpty {
                store.runSelfCheck()
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: symbol)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                if tab == .selfCheck && !store.selfCheckItems.isEmpty {
                    Circle()
                        .fill(store.selfCheckFailCount > 0 ? Color.red : (store.selfCheckWarnCount > 0 ? Color.orange : Color.green))
                        .frame(width: 5, height: 5)
                }
                Image(systemName: active ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(active ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }

    // MARK: - Drawer 1: Real-time Sparklines (6 Metrics)

    private var chartsDrawer: some View {
        CardContainer(padding: 9) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    SparklineCard(title: "CPU 温度", value: "\(store.snap.cpuTemp)°C",
                                  series: store.cpuTempHistory, maxVal: 100, color: .orange)
                    SparklineCard(title: "GPU 温度", value: "\(store.snap.gpuTemp)°C",
                                  series: store.gpuTempHistory, maxVal: 100, color: .red)
                }
                HStack(spacing: 6) {
                    SparklineCard(title: "CPU 频率", value: store.snap.cpuMHz > 0 ? String(format: "%.2f GHz", store.snap.cpuMHz / 1000.0) : "--",
                                  series: store.cpuFreqHistory, maxVal: 5500, color: .blue)
                    SparklineCard(title: "GPU 核心频率", value: store.snap.gpuCoreMHz > 0 ? "\(store.snap.gpuCoreMHz) MHz" : "--",
                                  series: store.gpuClockHistory, maxVal: 3000, color: .purple)
                }
                HStack(spacing: 6) {
                    SparklineCard(
                        title: store.snap.systemTotalWatts != nil ? "整机功耗 (电池)" : "CPU 封装功耗",
                        value: store.snap.systemTotalWatts.map { String(format: "%.1f W", $0) } ?? String(format: "%.1f W", store.snap.cpuWatts),
                        series: store.snap.systemTotalWatts != nil ? store.systemPowerHistory : store.cpuPowerHistory,
                        maxVal: 100, color: .indigo
                    )
                    SparklineCard(title: "平均风扇转速", value: "\((store.snap.fan1 + store.snap.fan2)/2) RPM",
                                  series: store.fanRpmHistory, maxVal: 5500, color: .cyan)
                }
            }
        }
    }

    // MARK: - Drawer 2: Environment Self-Check

    private var selfCheckDrawer: some View {
        CardContainer(padding: 9) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Label("运行环境自检", systemImage: "stethoscope")
                        .font(.system(size: 11.5, weight: .semibold))

                    if !store.selfCheckItems.isEmpty {
                        if store.selfCheckFailCount > 0 {
                            badge("\(store.selfCheckFailCount) 项异常", color: .red)
                        } else if store.selfCheckWarnCount > 0 {
                            badge("\(store.selfCheckPassCount) 正常 · \(store.selfCheckWarnCount) 提示", color: .orange)
                        } else {
                            badge("\(store.selfCheckPassCount)/\(store.selfCheckItems.count) 全部通过", color: .green)
                        }
                    }

                    Spacer()

                    Button {
                        store.runSelfCheck()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(store.isRunningSelfCheck ? "检测中…" : "重新自检")
                                .font(.system(size: 10, weight: .medium))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(store.isRunningSelfCheck)

                    Button("复制") {
                        store.copySelfCheckReport()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(store.selfCheckItems.isEmpty)

                    Button("导出") {
                        store.exportDiagnostics()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if store.isRunningSelfCheck && store.selfCheckItems.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在检测内核驱动、EC 通信、CPPC/功耗墙与自启环境…")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 8)
                } else {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(store.selfCheckItems) { item in
                                HStack(alignment: .top, spacing: 7) {
                                    Image(systemName: selfCheckIcon(item.status))
                                        .font(.system(size: 11))
                                        .foregroundColor(selfCheckColor(item.status))
                                        .padding(.top, 1.5)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        HStack {
                                            Text(item.title)
                                                .font(.system(size: 10.5, weight: .semibold))
                                            Spacer()
                                        }
                                        Text(item.detail)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        if let hint = item.hint {
                                            Text("↳ \(hint)")
                                                .font(.system(size: 9.5))
                                                .foregroundColor(selfCheckColor(item.status).opacity(0.95))
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4.5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(Color.primary.opacity(0.035))
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 196)
                }
            }
        }
    }

    private func selfCheckIcon(_ status: SelfCheckStatus) -> String {
        switch status {
        case .pass: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.octagon.fill"
        }
    }

    private func selfCheckColor(_ status: SelfCheckStatus) -> Color {
        switch status {
        case .pass: return .green
        case .warn: return .orange
        case .fail: return .red
        }
    }

    // MARK: - Drawer 3: Preferences & Logging

    private var settingsDrawer: some View {
        CardContainer(padding: 9) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("界面外观")
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.appearance },
                        set: { store.setAppearance($0) }
                    )) {
                        ForEach(AppAppearance.allCases) { ap in
                            Text(ap.title).tag(ap)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 210)
                }

                HStack(spacing: 7) {
                    Text("菜单栏:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    sbToggle("CPU°C", isOn: $store.sbShowCPU)
                    sbToggle("GPU°", isOn: $store.sbShowGPU)
                    sbToggle("频率", isOn: $store.sbShowFreq)
                    sbToggle("功耗", isOn: $store.sbShowPower)
                    sbToggle("转速", isOn: $store.sbShowFan)
                }

                HStack {
                    Toggle("隐藏 Dock 图标", isOn: Binding(
                        get: { store.hideDockIcon },
                        set: { store.setHideDockIcon($0) }
                    ))
                    .font(.system(size: 11))
                    .toggleStyle(.checkbox)

                    Toggle("登录自启", isOn: Binding(
                        get: { store.launchAtLogin },
                        set: { store.setLaunchAtLogin($0) }
                    ))
                    .font(.system(size: 11))
                    .toggleStyle(.checkbox)
                    .padding(.leading, 8)

                    Spacer()

                    Button("导出诊断") {
                        store.exportDiagnostics()
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if store.gpuBoostAvailable {
                    HStack(spacing: 8) {
                        Toggle("插电自动开启 / 拔电自动关闭 GPU 满频", isOn: Binding(
                            get: { store.gpuBoostAutoPower },
                            set: { store.setGPUBoostAutoPower($0) }
                        ))
                        .font(.system(size: 11))
                        .toggleStyle(.checkbox)

                        Spacer()

                        Button(store.gpuBoostOn ? "关闭满频" : "开启满频") {
                            store.toggleGPUBoost()
                        }
                        .font(.system(size: 10, weight: .medium))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(store.gpuBoostBusy)
                    }
                }

                Divider().opacity(0.35)

                // Log output controls
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Toggle("日志输出", isOn: Binding(
                            get: { store.logEnabled },
                            set: { store.setLogEnabled($0) }
                        ))
                        .font(.system(size: 11, weight: .medium))
                        .toggleStyle(.checkbox)

                        Toggle("含遥测采样", isOn: Binding(
                            get: { store.logTelemetry },
                            set: { store.setLogTelemetry($0) }
                        ))
                        .font(.system(size: 10.5))
                        .toggleStyle(.checkbox)
                        .disabled(!store.logEnabled)
                        .opacity(store.logEnabled ? 1.0 : 0.5)

                        Spacer()

                        Button(showInlineLogViewer ? "收起日志" : "查看日志") {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showInlineLogViewer.toggle()
                            }
                        }
                        .font(.system(size: 10, weight: .medium))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Button("打开目录") {
                            store.openLogFolder()
                        }
                        .font(.system(size: 10, weight: .medium))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    if store.logEnabled {
                        Text("日志路径：\(ZfanLogger.shared.displayLogPath)（超 2MB 自动轮转）")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    if showInlineLogViewer {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("实时运行日志（最近 \(store.recentLogs.count) 条）")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("复制") { store.copyRecentLogs() }
                                    .font(.system(size: 9.5, weight: .medium))
                                    .buttonStyle(.plain)
                                    .foregroundColor(.accentColor)
                                Button("清空") { store.clearLogs() }
                                    .font(.system(size: 9.5, weight: .medium))
                                    .buttonStyle(.plain)
                                    .foregroundColor(.secondary)
                                    .padding(.leading, 6)
                            }
                            ScrollView(.vertical, showsIndicators: true) {
                                LazyVStack(alignment: .leading, spacing: 2) {
                                    if store.recentLogs.isEmpty {
                                        Text("(暂无日志记录)")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    } else {
                                        ForEach(store.recentLogs.reversed()) { entry in
                                            Text(entry.formattedLine)
                                                .font(.system(size: 9, design: .monospaced))
                                                .foregroundColor(logColor(entry.level))
                                                .textSelection(.enabled)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                }
                                .padding(6)
                            }
                            .frame(height: 112)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.black.opacity(0.18))
                            )
                        }
                    }
                }

                HStack(spacing: 6) {
                    healthPill("EC", ok: store.snap.ecOK)
                    healthPill("CPPC", ok: store.snap.cppc.supported)
                    healthPill("功耗墙", ok: store.snap.ecpl.supported)
                    Spacer()
                    Text("Zfan 3.1.1 · MIT · xiaoyizpast")
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func logColor(_ level: LogLevel) -> Color {
        switch level {
        case .info: return .primary
        case .warn: return .orange
        case .error: return .red
        case .telemetry: return .cyan
        }
    }

    private func sbToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: Binding(
            get: { isOn.wrappedValue },
            set: {
                isOn.wrappedValue = $0
                store.updateStatusBarPrefs()
            }
        ))
        .font(.system(size: 10.5))
        .toggleStyle(.checkbox)
    }

    private func healthPill(_ name: String, ok: Bool) -> some View {
        HStack(spacing: 3) {
            Circle()
                .fill(ok ? Color.green : Color.red)
                .frame(width: 5.5, height: 5.5)
            Text(name)
                .font(.system(size: 9.5, weight: .medium))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.primary.opacity(0.06))
        .clipShape(Capsule())
    }
}

// MARK: - Reusable Components

struct CardContainer<Content: View>: View {
    var padding: CGFloat = 10
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
    }
}

struct DetailedMetricCard: View {
    let icon: String
    let title: String
    let badgeText: String
    let badgeColor: Color
    let primary: String
    let primaryColor: Color
    let secondaryHeadline: String
    let detailLeft: String
    let detailRight: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(.secondary)
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(badgeText)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(badgeColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(badgeColor.opacity(0.14))
                    .clipShape(Capsule())
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(primary)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundColor(primaryColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(secondaryHeadline)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(.primary.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }

            HStack(spacing: 4) {
                Text(detailLeft)
                    .font(.system(size: 8.8, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                Text(detailRight)
                    .font(.system(size: 8.8, weight: .medium, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.075), lineWidth: 0.8)
        )
    }
}

struct SparklineCard: View {
    let title: String
    let value: String
    let series: [Double]
    let maxVal: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
                Text(value)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(color)
            }
            GeometryReader { _ in
                Canvas { ctx, size in
                    guard series.count > 1 else { return }
                    let peak = max(maxVal, series.max() ?? 1)
                    var line = Path()
                    var fill = Path()
                    for (i, v) in series.enumerated() {
                        let x = size.width * CGFloat(i) / CGFloat(max(series.count - 1, 1))
                        let y = size.height * (1.0 - CGFloat(min(max(v / peak, 0), 1)))
                        if i == 0 {
                            line.move(to: CGPoint(x: x, y: y))
                            fill.move(to: CGPoint(x: x, y: size.height))
                            fill.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            line.addLine(to: CGPoint(x: x, y: y))
                            fill.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    fill.addLine(to: CGPoint(x: size.width, y: size.height))
                    fill.closeSubpath()
                    ctx.fill(fill, with: .linearGradient(
                        Gradient(colors: [color.opacity(0.32), color.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: size.height)
                    ))
                    ctx.stroke(line, with: .color(color), lineWidth: 1.5)
                }
            }
            .frame(height: 38)
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }
}

// MARK: - Interactive 4-Point Thermal Fan Curve View

struct InteractiveFanCurveView: View {
    let points: [CurvePoint]
    let currentTemp: Double
    let targetPct: Double
    let onDrag: (Int, Double, Double) -> Void
    let onDragEnd: () -> Void

    @State private var draggingIndex: Int? = nil

    private let minT = 30.0, maxT = 100.0
    private let minS = 30.0, maxS = 90.0

    var body: some View {
        GeometryReader { geo in
            let insetL: CGFloat = 28, insetR: CGFloat = 10, insetT: CGFloat = 10, insetB: CGFloat = 16
            let plotW = max(geo.size.width - insetL - insetR, 1)
            let plotH = max(geo.size.height - insetT - insetB, 1)

            let toScreen: (Double, Double) -> CGPoint = { t, s in
                let x = insetL + CGFloat((t - minT) / (maxT - minT)) * plotW
                let y = insetT + (1.0 - CGFloat((s - minS) / (maxS - minS))) * plotH
                return CGPoint(x: x, y: y)
            }

            let toValues: (CGPoint) -> (Double, Double) = { pt in
                let t = minT + Double((pt.x - insetL) / plotW) * (maxT - minT)
                let s = minS + Double(1.0 - (pt.y - insetT) / plotH) * (maxS - minS)
                return (min(max(t, minT), maxT), min(max(s, minS), maxS))
            }

            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    for pct in stride(from: 30.0, through: 90.0, by: 20.0) {
                        let y = toScreen(minT, pct).y
                        var p = Path()
                        p.move(to: CGPoint(x: insetL, y: y))
                        p.addLine(to: CGPoint(x: insetL + plotW, y: y))
                        ctx.stroke(p, with: .color(.primary.opacity(0.08)), lineWidth: 0.7)
                        ctx.draw(
                            Text("\(Int(pct))%").font(.system(size: 8.5, design: .monospaced)).foregroundColor(.secondary),
                            at: CGPoint(x: 13, y: y)
                        )
                    }
                    for temp in stride(from: 30.0, through: 100.0, by: 10.0) {
                        let x = toScreen(temp, minS).x
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: insetT))
                        p.addLine(to: CGPoint(x: x, y: insetT + plotH))
                        ctx.stroke(p, with: .color(.primary.opacity(0.07)), lineWidth: 0.7)
                        if Int(temp) % 20 == 0 || temp == 30 || temp == 100 {
                            ctx.draw(
                                Text("\(Int(temp))°").font(.system(size: 8.5, design: .monospaced)).foregroundColor(.secondary),
                                at: CGPoint(x: x, y: insetT + plotH + 9)
                            )
                        }
                    }

                    let sorted = points.sorted { $0.temp < $1.temp }
                    guard let first = sorted.first, let last = sorted.last else { return }

                    var line = Path()
                    var fill = Path()
                    let pStart = toScreen(minT, first.speed)
                    line.move(to: pStart)
                    fill.move(to: CGPoint(x: insetL, y: insetT + plotH))
                    fill.addLine(to: pStart)

                    for pt in sorted {
                        let sp = toScreen(pt.temp, pt.speed)
                        line.addLine(to: sp)
                        fill.addLine(to: sp)
                    }

                    let pEnd = toScreen(maxT, last.speed)
                    line.addLine(to: pEnd)
                    fill.addLine(to: pEnd)
                    fill.addLine(to: CGPoint(x: insetL + plotW, y: insetT + plotH))
                    fill.closeSubpath()

                    ctx.fill(fill, with: .linearGradient(
                        Gradient(colors: [Color.cyan.opacity(0.28), Color.blue.opacity(0.03)]),
                        startPoint: CGPoint(x: 0, y: insetT),
                        endPoint: CGPoint(x: 0, y: insetT + plotH)
                    ))
                    ctx.stroke(line, with: .color(.cyan), lineWidth: 2.2)

                    if currentTemp >= 20 {
                        let clampedT = min(max(currentTemp, minT), maxT)
                        let livePt = toScreen(clampedT, min(max(targetPct, minS), maxS))
                        let glow = Path(ellipseIn: CGRect(x: livePt.x - 6, y: livePt.y - 6, width: 12, height: 12))
                        ctx.fill(glow, with: .color(.orange.opacity(0.28)))
                        let dot = Path(ellipseIn: CGRect(x: livePt.x - 3.5, y: livePt.y - 3.5, width: 7, height: 7))
                        ctx.fill(dot, with: .color(.orange))
                    }
                }

                ForEach(Array(points.enumerated()), id: \.element.id) { idx, pt in
                    let sp = toScreen(pt.temp, pt.speed)
                    let active = (draggingIndex == idx)
                    ZStack {
                        if active {
                            Text("\(Int(pt.temp))°C · \(Int(pt.speed))%")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.8))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                                .offset(y: -18)
                        }
                        Circle()
                            .fill(active ? Color.white : Color.cyan)
                            .frame(width: active ? 13 : 10, height: active ? 13 : 10)
                            .overlay(Circle().stroke(Color.blue, lineWidth: 2))
                            .shadow(color: .cyan.opacity(0.45), radius: active ? 4 : 1)
                    }
                    .position(sp)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                draggingIndex = idx
                                let (t, s) = toValues(val.location)
                                onDrag(idx, t, s)
                            }
                            .onEnded { _ in
                                draggingIndex = nil
                                onDragEnd()
                            }
                    )
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }
}

// MARK: - Native macOS Blur Background

struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
