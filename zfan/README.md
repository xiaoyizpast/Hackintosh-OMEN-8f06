[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Zfan 3.2.0 — Fan, Frequency Cap, Power Limit, GPU Boost & Telemetry Control for HP OMEN 16 (8F06)

**Complete G-Helper-style SwiftUI control center + `ECFanPMIO.kext` (0.2) for HP OMEN 16 (`103c:8f06`, Ryzen 9 9955HX + auto-detected RTX 5060 / 5070 / 5070 Ti / 5080 / 5090 Laptop).**

| Item | Specification |
|---|---|
| Model | HP HyperX OMEN PRO 16 / HP OMEN 16-ap1xxx (board `103c:8f06`) |
| OS | macOS 13+ (verified on macOS `26.7.3 / 25G342`) |
| Fan Control | EC manual mode `0x62=0x0E`, targets `0x34/0x35` (100 RPM units, 5000 RPM hard cap), 4-point custom curve |
| **CPU Power Limit** | **Pure EC `0x37` (`OSPL`) / `0x38` (`OSPT`)** (`15–85 W` or `0xFE` unlimited; zero WMI/SMI) |
| **CPU Frequency Cap** | **All-core AMD `MSR_AMD_CPPC_REQ` (`0xC00102B3`)** (`MinPerf=37`, `MaxPerf=37–231`, `EPP=0–255`; safe SMU V/F) |
| **GPU Telemetry (Rootless)** | Direct `NVRM` UserClient (`0x20801037` / `0x20802068`) reading real-time **RTX 50 Core (GPC MHz), Memory (MCLK MHz) & P-State (P0–P8)** |
| **System Power** | Real-time CPU RAPL (`0xC0010299/B`) + exact **Battery Total System Power (`V × |A|`)** via `AppleSmartBattery` |
| **GPU Boost Auto-Switch** | Built-in quick toggle & AC/Battery auto-switch for NullMoth `nvmtl-boost` (fixes 240Hz Stage Manager animation drops) |
| Author & License | `@xiaoyizpast` · MIT License |

## Highlights (3.0.0 → 3.2.0)

- **3.2.0 (2026-12-12)**:
  - **Automatic NVIDIA Blackwell Laptop GPU Detection**: Reads live PCI `device-id`, `subsystem-id`, `model`, `VRAM,totalMB`, and `nvrm-gpu-profile` directly from IORegistry — automatically adapts UI labels, real total VRAM (`8 GB / 12 GB / 16 GB / 24 GB`), and diagnostics for **RTX 5060 (`0x2D19`/`0x2D59`, GB206, 45–115W)**, **RTX 5070 (`0x2D18`/`0x2D58`, GB206, 50–115W)**, **RTX 5070 Ti (`0x2F18`/`0x2F58`, GB205, 60–140W)**, **RTX 5080 (`0x2C19`/`0x2C59`, GB203, 80–175W)**, and **RTX 5090 (`0x2C18`/`0x2C58`, GB203, 95–175W)**.
  - **GPU-Tier-Aware Dual-Sensor Fan Curve & Temperature Fallback**: Fan curve now tracks `max(CPU, GPU + tierBias)` with GPU-tier recommended default curves for higher-TGP RTX 5070 Ti (140W) / RTX 5080 (175W) models, and falls back to `GPUTemp.kext` IORegistry `Temperature` whenever EC `0xB7` reports `0`.
  - **Self-Check Upgrade**: Added a dedicated GPU Model & VRAM auto-detection check item.
- **3.1.1 (2026-12-12)**: Reduced background idle CPU usage from ~21% down to **0.0%** by skipping slow kernel `IODelay` MSR (`kern.cpufreq` / `kern.cpupower`) and NVRM telemetry polls whenever the popover panel is closed.
- **3.1.0 (2026-12-11)**:
  - Added `NVRMTelemetry.swift` — rootless live **RTX 50 GPU Core/Memory clocks & P-State** directly from NullMoth `NVRM`.
  - Upgraded to 2×2 high-density telemetry cards + 6 live sparklines (CPU Temp, GPU Temp, CPU Freq, GPU Core Freq, Total/CPU Power, Fan RPM) and exact battery total system power (`V × |A|`).
- **3.0.1 (2026-12-11)**: Added NullMoth **`nvmtl-boost` quick toggle** & AC/Battery automatic switching (passwordless scoped helper `/usr/local/bin/zfan-gpuboost`).
- **3.0.0 (2026-12-10)**: Complete G-Helper-style SwiftUI redesign with custom app icon, CPU-temp-only default menu bar display, continuous sliders for CPPC / EC Power Limit / EPP / Fan, pin-to-float window, Environment Self-Check drawer, file logging (`~/Library/Logs/Zfan/zfan.log`), and `.dmg` packaging.

## Quick Install

Download **`Zfan-3.2.0-macos.dmg`** from [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases), or build & install from source:

```bash
bash zfan/build.sh --dmg
sudo bash zfan/setup.sh
```

Reboot once and verify:

```bash
sysctl kern.cppc kern.ecpl kern.ecfan
fan profile office
```

## CLI Quick Reference

```bash
fan status / 70 / max / auto
fan profile [eco|office|balanced|full]
fan power   [status|15-85|ospl:ospt|default|unlimited]
fan cppc    [status|eco|office|balanced|full|reset|max=N|mhz=M|min=N|epp=N|min:max:epp]
amd-epp status / value 255 / cpb off
```

## Safety

- `ECFanPMIO.kext` never touches EC or MSRs at boot; writes occur only on explicit `sysctl` / app requests.
- Never modifies voltage or P-State tables (`0xC0010064`); validates `AuthenticAMD` + `CPUID 0x80000008 EBX[27]` and clamps values to `CPPC_CAP1`.
- To reset any state: run `fan auto`, `fan power default`, or power-cycle the laptop.

---

<a id="简体中文"></a>

# Zfan —— HP HyperX OMEN PRO 16（8F06）风扇 / 频率 / 功耗墙控制


**风扇控制 + CPU 精确频率上限（CPPC）+ CPU 功耗墙（EC `0x37/0x38`）+ 自动识别 RTX 5060/5070/5070 Ti/5080 实时频率/P-State + 电池整机功耗，已升级至 3.2.0（`ECFanPMIO` 0.2）。**

> ✅ **已更新（macOS 26.7.3 实机编译与验证通过）**：仓库内 `zfan/kext/ECFanPMIO.kext` 已更新为 **`0.2`** 预编译二进制（已通过 `_kmod_info` 校验，macOS 26.7.3 实测 `kern.cppc` 与 `kern.ecpl` 全部生效）。如需从源码重新编译 `Zfan.app` 或修改代码，可运行 `bash zfan/build.sh` 后再执行 `sudo bash zfan/setup.sh`。

| 项目 | 说明 |
|---|---|
| 机型 | HP HyperX OMEN PRO 16（主板 `103c:8f06`） |
| 系统 | macOS 12+（本机在 macOS 26.x 验证） |
| 风扇控制 | EC 手动模式 `0x62=0x0E`，目标 `0x34/0x35`（单位 100 RPM，硬上限 5000 RPM） |
| **CPU 功耗墙** | **纯写 EC `0x37` (`OSPL`) / `0x38` (`OSPT`)**（单位 1W，安全范围 `15–85W` / `0xFE` 不限，无需 WMI/SMI） |
| **CPU 频率上限** | **全核写 AMD `MSR_AMD_CPPC_REQ` (`0xC00102B3`)**（`MinPerf=37`、`MaxPerf=37–226`、`EPP=0–255`，SMU 自动安全配压） |
| 转速 / 温度 | EC `0xB0–0xB3` / `0x57` / `0xB7` |
| CPU 功耗 / 频率 | RAPL (`0xC0010299/B`) / APERF-MPERF (`0xE7/E8`) |
| 作者 | xiaoyizpast · MIT |

## 3.2.0 更新（2026-12-12）

- **全系 RTX 50 移动版 GPU 自动识别与适配（无需手动切换）**：
  - 启动时直接读取 IORegistry PCI `device-id`、`subsystem-id`、`model`、`VRAM,totalMB` 与 NullMoth `nvrm-gpu-profile`，自动适配 UI 标题、真实显存总容量（`8G / 12G / 16G / 24G`）、主板 ID、自检报告与诊断信息：
    - **RTX 5060 Laptop**（`10DE:2D19` / `2D59`，`GB206`，8 GB GDDR7，官方 TGP 45–115 W）
    - **RTX 5070 Laptop**（`10DE:2D18` / `2D58`，`GB206`，8 / 12 GB GDDR7 动态识别，官方 TGP 50–115 W）
    - **RTX 5070 Ti Laptop**（`10DE:2F18` / `2F58`，`GB205`，12 GB GDDR7，官方 TGP 60–140 W）
    - **RTX 5080 Laptop**（`10DE:2C19` / `2C59`，`GB203`，16 GB GDDR7，官方 TGP 80–175 W）
    - **RTX 5090 Laptop**（`10DE:2C18` / `2C58`，`GB203`，24 GB GDDR7，官方 TGP 95–175 W）
- **高 TGP 机型双传感器温控曲线 & GPU 温度回退**：
  - 温控曲线升级为 **CPU + GPU 双传感器联合驱动**（针对 140W 的 5070 Ti 与 175W 的 5080 内置更积极的推荐默认曲线与 GPU 温度偏置，避免高负载下 GPU 过热而风扇滞后；达到 CPU ≥ 95°C 或 GPU ≥ 86°C 自动拉至 90% 保护）
  - 当 EC `0xB7` 返回 `0` 时，自动回退读取 `GPUTemp.kext` 发布的 IORegistry `Temperature` 温度传感器
- **环境自检新增「GPU 型号与显存自动识别」检测项**。

## 3.1.1 更新（2026-12-12）

- **后台空闲 CPU 占用从 ~21% 降至 0.0%**：面板收起时跳过会触发内核 `IODelay`（50ms / 100ms）的 `kern.cpufreq` / `kern.cpupower` 与 NVRM 频率采样（状态栏仅显示 CPU 温度时零额外开销），打开面板立即恢复全量 2 秒刷新。

## 3.1.0 更新（2026-12-11）

- **突破读取 RTX 50 系 GPU 实时核心频率 / 显存频率 / P-State（免 root、免额外 kext）**：
  - 新增 `NVRMTelemetry.swift`，通过 NullMoth `NVRM` UserClient 调用 `NV2080_CTRL_CMD_CLK_PMUMON_CLK_DOMAINS_GET_SAMPLES`（`0x20801037`）与 `NV2080_CTRL_CMD_PERF_GET_CURRENT_PSTATE`（`0x20802068`），实时读取 **GPU 核心频率（GPC MHz）**、**显存频率（MCLK MHz）** 与 **P-State（P0–P8）**
- **2×2 高密度详细遥测面板 + 6 项趋势图**：
  - **CPU 卡片**：实时温度、实时频率（过滤 `kern.cpufreq` 偶发 `0` 脏读）、实时封装功耗（AMD RAPL）与当前设定上限对照
  - **GPU 卡片**：实时温度、核心频率（MHz）、显存频率（MHz）、P-State 档位、占用率与显存占用；独立 GPU 功耗传感器在 NullMoth 3.4.1 未暴露（电池模式显示其余平台参考值，绝不伪造数据）
  - **整机功耗卡片**：读取 `AppleSmartBattery` 实时电压与瞬时电流——电池模式下显示**精确整机功耗（`V × |A|`）**及 `CPU / 其余平台` 拆分；插电模式显示 CPU 实测功耗与充电功率
  - **趋势图抽屉升级为 6 格**：CPU 温度、GPU 温度、CPU 频率、GPU 核心频率、整机/CPU 功耗、平均风扇转速

## 3.0.1 更新（2026-12-11）

- **新增 NullMoth GPU 满频（`nvmtl-boost`）一键快捷切换与电源自动联动**：
  - 面板右上角新增 **`GPU满频` / `GPU节能`** 胶囊快捷按钮，状态栏右键菜单同步新增一键切换项（2 秒内生效，解决 240Hz / 台前调度等突发动画因 GPU 待机 P8 低频导致的掉帧）
  - 默认开启 **电源自动联动**：插电自动开启 GPU 满频、拔电（电池模式）自动关闭省电（双采样防抖，手动点按钮后保持直到下次插拔电源）
  - 环境自检新增 `nvmtl-boost` 守护与免密助手（`zfan/bin/zfan-gpuboost`）检测项；未安装 `nvmtl-boost` 的机器会自动隐藏相关按钮

## 3.0.0 全面重构（G-Helper 风格 · SwiftUI + 新图标）

- **G-Helper 风格紧凑控制面板（菜单栏即点即开 + 支持固定悬浮窗）**：
  - 左键点击菜单栏图标弹出紧凑面板（点击右上角 `📌` 可固定为独立悬浮窗），右键支持一键切换模式与恢复自动风扇
  - 顶部 4 格实时传感器状态条（CPU 温/频/功耗、GPU 温/占用/显存、双风扇 RPM、内存/负载）
  - 4 套 G-Helper 风格模式卡片（`静音 25W` / `办公 35W` / `均衡 45W` / `狂暴 55W`），手动微调时自动标识「自定义参数」
- **精细化拉条调节（带 140ms 防抖与实时 GHz / W 读数）**：
  - **CPU 频率上限拉条（CPPC `MaxPerf`）**：动态读取本机 `kern.cppc` 真实上限（9955HX 为 `37..231`），平滑拖动 `0.6 GHz ↔ 满血`，附一键「满血」复位
  - **CPU 功耗墙拉条（EC `0x37/0x38`）**：`15–85W` 逐瓦调节 + 独立「不限 (`0xFE`)」开关
  - **加速偏好（EPP）连续拉条**：`0 (性能优先) ↔ 255 (极致省电)`，并向 `zfan-boot.sh` 写入 `eppRaw` 精确值
  - **风扇三模切换**：`自动 (BIOS)` / `固定转速拉条 (30%–90%)` / **全新交互式 4 点温控曲线**（带当前温度实时橘色工作点、拖动坐标气泡、自动防交叉与防除零保护）
- **全新定制应用图标**：暗钛金属圆角矩形 + 7 叶涡轮风扇 + 青橙温控刻度环（`zfan/assets/AppIcon.icns`）
- **状态栏极简默认与内置诊断工具**：
  - **状态栏默认仅显示 CPU 温度**（如 `54°C`），设置抽屉仍支持按需勾选 GPU 温度 / 频率 / 功耗 / 转速
  - **内置「环境自检」抽屉**：一键核验系统/CPU、ECFanPMIO 内核驱动、EC 传感器与风扇通信、CPPC 频率上限、EC 功耗墙、MSR 实时频/功耗、状态文件权限及安装/自启环境，支持复制自检报告与导出诊断包
  - **内置「日志输出」选项**：支持开启文件日志（`~/Library/Logs/Zfan/zfan.log`，2MB 自动轮转）、可选遥测采样记录、面板内实时查看/复制/清空日志与一键打开日志目录
  - **一键打包 DMG**：运行 `bash zfan/build.sh --dmg` 或 `bash zfan/package-dmg.sh` 生成 `Zfan-3.0.0-macos.dmg`
- **底层 Bug 彻底修复**：
  - **零主线程卡顿**：所有 `sysctl`（含 `kern.cpufreq`/`kern.cpupower` 150ms 采样）与 `IOKit` 读取全部移至后台串行队列
  - **单实例防多开**：重复启动或登录恢复时自动唤醒已有实例，杜绝双图标与 EC 并发冲突
  - **统一登录自启检测**：兼容 `/Library/LaunchAgents` 与 `~/Library/LaunchAgents`，不再重复创建两份自启项
  - **电池自动省电防抖**：双采样周期防抖，拔电自动切 `25W · 2.2G`，插电自动恢复

## 2.4.0 更新（2026-12-09）

- **`ECFanPMIO.kext` 0.2**：
  - 新增 `kern.cppc` / `kern.cppc_set`：先经 CPUID 校验 `AuthenticAMD` + `X86_FEATURE_CPPC` (`0x80000008 EBX[27]`)，再通过 `mp_rendezvous_no_intrs` 全核同步写入 `MSR 0xC00102B3`（并确保 `0xC00102B1` 开启），强制钳位在 `CPPC_CAP1` `[lowest, highest]` 范围内
  - 新增 `kern.ecpl` / `kern.ecpl_set`：直接读写 EC `0x37 (OSPL)` / `0x38 (OSPT)`（实测在停用 `HPOmenCap` 后 100% 纯 EC 固件生效，25W 稳锁 `25.0 ± 0.1W`）
  - 新增 `IOLock` EC 并发互斥锁与双读一致性校验（过滤并发轮询偶发的 `0x90` 脏读）
  - 修正 `kern.ecwrite` 白名单，新增 `0x37 / 0x38 / 0x39`（原注释误把电池寄存器 `0x30 BTPL` 当作 PL1）
- **`Zfan.app` 2.4.0 & `fan` CLI & `zfan-boot.sh`**：
  - 性能页新增 4 套一键预设（`续航 25W` / `办公 35W ★` / `均衡 45W` / `满血 55W`）、CPPC `MaxPerf` 下拉与 EC 功耗墙下拉
  - 电池自动省电升级为 `25W + CPPC 37:76:255`，增加状态防抖并在插回 AC 后自动恢复用户配置
  - 新增 `zfan/build.sh`（macOS 无需 Xcode 工程一键编译 `.kext` + `Zfan.app`）
  - 向下兼容旧版 `0.1` kext（未检测到 `kern.cppc` / `kern.ecpl` 时自动回退到原 `EPP` 逻辑）

## 2.3.1 更新

- 启动时恢复上次保存的 EPP / CPB / 电池策略 / 风扇预设 / 曲线
- 修复 LaunchAgent 路径（`Fan Control.app` → `Zfan.app`）
- 新增开机守护：登录前按 `/Users/Shared/zfan-state.plist` 接管
- 风扇请求硬上限：App 90%，kext 5000 RPM，避免 6000+ 过冲
- 睡眠自动切 `auto`，唤醒恢复配置

## 推荐预设（9955HX + 8F06 实测标定）

线性区（`MaxPerf = 45–155`）满足 $\text{Freq (MHz)} \approx \text{MaxPerf} \times 28.65$（误差 < 0.5%）：

| 预设 | `fan profile` | EC `0x37/0x38` | CPPC `min:max:epp` | 实测频率上限 | 适用场景 |
|---|---|---|---|---|---|
| 续航 / 超静音 | `eco` | `25` (25W) | `37:76:255` | ≈ 2.19 GHz | 电池、纯文字 / 挂机 |
| 日常办公 ★ | `office` | `35` (35W) | `37:115:192` | ≈ 3.30 GHz | 推荐日常，低温静音 |
| 均衡编译 | `balanced` | `45` (45W) | `37:135:128` | ≈ 3.87 GHz | 甜点上限，避免冲 98°C |
| 满血默认 | `full` | `55` (55W) | `37:226:0` | 满血 | 原厂平衡默认 |

## 编译与一键安装（macOS）

```bash
# 1. 需要 Xcode Command Line Tools（xcode-select --install）
bash zfan/build.sh --dmg

# 2. 写入 EFI、安装 Zfan.app / fan CLI / 开机守护
sudo bash zfan/setup.sh
```

安装完成后**重启一次**，验证：

```bash
sysctl kern.cppc kern.ecpl kern.ecfan
fan profile office
```

## 命令行

```bash
# 风扇
fan status / 70 / max / auto

# 一键功耗 + 频率预设
fan profile eco       # 25W + ~2.19 GHz + EPP 255
fan profile office    # 35W + ~3.30 GHz + EPP 192（推荐）
fan profile balanced  # 45W + ~3.87 GHz + EPP 128
fan profile full      # 55W + 满血 + EPP 0

# 单独调 CPU 功耗墙（EC 0x37 OSPL / 0x38 OSPT）
fan power status
fan power 35          # 15–85W（同时写 0x37 和 0x38）
fan power 45:25       # 分别写 OSPL:OSPT
fan power default     # 恢复 55W
fan power unlimited   # 写入 0xFE（不限）

# 单独调 CPU 频率上限（CPPC MSR 0xC00102B3）
fan cppc status
fan cppc mhz=3300     # 自动按 /28.65 换算 MaxPerf
fan cppc max=115      # 37–226
fan cppc 37:115:192   # min:max:epp 原子写入
fan cppc reset        # 恢复 37:226:0

# 旧版 EPP 工具（兼容保留）
amd-epp status / value 255 / cpb off
```

## 安全与风险

- kext **启动时不访问 EC、不写任何 MSR**，仅在 `sysctl` 或 App 显式请求时执行
- **绝不修改电压与 P-State 表（`0xC0010064`）**，CPPC 由 SMU 内部自动安全配压
- EC 事务带 `IOLock` 互斥、IBF/OBF 超时与双读校验；功耗墙硬钳位 `15–85W`（另允许 `0xFE`）
- 极端情况下 EC 状态异常：`fan auto`、`fan power default` 或**彻底关机**即可恢复
- **注**：CPPC 与 EC `0x37/0x38` 行为已在 Windows 下通过 PawnIO（停用 `HPOmenCap`）完成硬件实测验证；macOS 端内核加载与生效请以 `sysctl kern.cppc kern.ecpl` + `kern.cpupower` 实测为准（参见 [PITFALLS-2.md](../PITFALLS-2.md#0-cpu-功耗与频率限制已突破2026-12-09-更新)）。

## 数据来源与状态

| 指标 / 控制 | 来源 | 状态 |
|---|---|---|
| CPU / GPU 温度 | EC `0x57` / `0xB7` | ✅ |
| 风扇转速 / 控制 | EC `0xB0–0xB3` / `0x34–0x35` | ✅ |
| CPU 频率读取 / 上限 | APERF-MPERF / CPPC `0xC00102B3` | ✅（需编译 0.2 kext 并重启） |
| CPU 功耗读取 / 功耗墙 | RAPL / EC `0x37–0x38` | ✅（需编译 0.2 kext 并重启） |
| GPU 核心/显存频率 & P-State | `NVRM` UserClient (`0x20801037` / `0x20802068`) | ✅（Zfan 3.1.0 已突破，免 root） |
| GPU 独立功耗 | NullMoth `NVRM` 未暴露 `PMGR_PWR_MONITOR` | ⚠️ 电池模式提供「整机 − CPU」参考 |
| 整机功耗 | `AppleSmartBattery`（`Voltage × InstantAmperage`） | ✅ 电池模式实测精确整机；插电无墙插传感器 |

## 许可

MIT，作者 xiaoyizpast。
