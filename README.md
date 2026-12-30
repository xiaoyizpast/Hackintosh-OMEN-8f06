[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# HP OMEN 16 (Board 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070) · macOS 26 Tahoe

> **Co-maintained Repository**: This project is the official merger of **[@xiaoyizpast/Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06)** and **[@Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)** (preserving full Git commit history and MIT licensing), co-maintained by **@xiaoyizpast** and **@Game-5040**.
>
> **Not a generic EFI** — tailored specifically for **HP OMEN 16 / HyperX OMEN PRO 16 (Board `8F06`, Subsystem `103c:8f06`)**. Do not apply directly to other motherboards.

[🪄 Turnkey Win/macOS GUI Installers](installer/README.md) · [🧾 Attribution Matrix (CREDITS)](CREDITS.md) · [📘 Full 22-Section Install Guide](docs/INSTALL-GUIDE-8F06.md) · [📚 Docs Index](docs/README.md) · [🌀 Zfan 3.2.0](zfan/README.md)

## Verified Hardware & Software Baseline

| Component | Verified Configuration (RTX 5060 & RTX 5070 both tested) |
|---|---|
| Model / Board | **HP HyperX OMEN PRO 16 / HP OMEN 16-ap1xxx** (Board `8F06`, `pci103c,8f06`) |
| CPU | AMD Ryzen 9 9955HX (16C/32T, Zen 5 Fire Range; real CPU name displayed in About This Mac) |
| Dedicated GPU | **NVIDIA GeForce RTX 5060 Laptop (`0x2D19`)** & **RTX 5070 Laptop (`0x2D18`)** · NullMoth **3.4.1** (Metal 4, Discrete MUX) |
| Built-in Display | 16" `2560×1600 @ 240Hz` eDP (full 16:10 Retina HiDPI ladder `1440×900`..`2048×1280` @ 240Hz) |
| Wi-Fi / Bluetooth | MediaTek MT7925 (PCI `14C3:7925` / USB `0E8D:8C38`) · `WTLWireless 0.15.5` + Continuity BLE stack |
| Audio / Built-in Mic | Realtek ALC245 (`NMXAudio` + optional 10-band CamillaDSP EQ) + AMD ACP6x PDM dual mic array (Siri supported) |
| OS / Bootloader | **macOS 26.7.3 Tahoe (`25G342`)** / Darwin `25.6.0` · OpenCore **1.0.9** · SMBIOS `MacBookPro16,2` |

> ⚠️ **Read [DISCLAIMER.md](DISCLAIMER.md) and [LICENSES.md](LICENSES.md) before use.** This repository contains **zero** proprietary NVIDIA binaries or GPL kexts (`boards/8F06/EFI/OC/Kexts/` is intentionally empty); all upstream drivers are fetched directly on your machine from their official releases.
>
> 💬 **QQ Community Group**: `1109117425`

## 1. Complete Feature Matrix (v2.0.0)

> Full per-component authorship, original repos, and licenses are listed in **[CREDITS.md](CREDITS.md)**.

| Feature | Status | Solution | Primary Credit |
|---|---|---|---|
| **Bootloader & Multi-boot** | ✅ | OpenCore 1.0.9 (Windows dual-boot incl. HP `bootmgfw` safe shim + Ubuntu triple-boot) | @xiaoyizpast & @Game-5040 |
| **Metal 4 GPU Acceleration** | ✅ | NullMoth NVIDIA **3.4.1** (installed via [1401](https://github.com/nullmoth/1401); keep stock clean `nvrm610.conf` or verified safe caches via `tools/hidpi/tune-nvrm-conf.sh`) | NullMoth |
| **Built-in 240Hz + Retina HiDPI & 12 GB BAR1 Fix** | ✅ | Apple Retina Display Override (`tools/display-hidpi/`) + `nvfbhidpi=1 nvfbdsr=1` (fixed 240Hz without `nvfbvrr=1`); **RTX 5070 12 GB**: optional 16 GB Static BAR1 (`tools/hidpi/test-bar1-16g.sh`, **13.0× faster VA ops**) + safe caches (`NVMTL_FC_SPEC=0`, **`10.5 → 153.8 fps`**) + Antigravity anti-VRAM-storm launcher ([guide](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)) | @xiaoyizpast & @Game-5040 |
| **Backlight & Persistence** | ✅ | `nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon | @Game-5040 / Acidanthera |
| **Wi-Fi (MT7925)** | ✅ | `WTLWireless 0.15.5` native macOS Wi-Fi menu (`mtkfe=native mtknativeif=1`) + 5 GHz hotspot | watchthelight-labs |
| **Bluetooth & Continuity Suite** | ✅ | `WTLWirelessBt` + `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + clean upstream AWDL (PR #17, `awdl-full-test` without local 31/32 hack): **AirDrop (30–45 MB/s), Universal Control, Apple Watch Unlock, Wired/Wireless Sidecar (60 fps hardware NVENC HEVC 420 via NullMoth 3.4.1 `NVMTL_NVENCVT=1` + `SidecarFix-NV` + `sidecar-fit-macos` daemon for Full Screen/Sidebar/Touch Bar), Continuity Camera effects & Wireless Desk View (`continuity-camera-caps` v1.1 allowlisted)** | KSLengYu / @Game-5040 / @xiaoyizpast |
| **Built-in Dual Mic & Siri** | ✅ | `ACPCapture.kext` (ACP6x PDM DMA) + `ACPMicPlugin.driver` (`'imic'` data source for Siri) | @Game-5040 (`acp6x-pdm-macos`) |
| **Speakers & 10-Band EQ** | ✅ | `NMXAudio` + optional BlackHole 2ch + CamillaDSP 10-band EQ (`audio/`) | @xiaoyizpast / NullMoth |
| **Fan / Freq Cap / Power Limit / Telemetry** | ✅ | **Zfan 3.2.0** + `ECFanPMIO.kext` (G-Helper UI, auto-detects RTX 5060/5070/5070 Ti/5080/5090 & real VRAM, CPPC `MSR 0xC00102B3`, EC `0x37/0x38` PL, rootless NVRM clocks/P-State, battery total power, dual-sensor fan curve, `nvmtl-boost` AC/battery auto-switch, 0.0% idle CPU) | @xiaoyizpast |
| **GPU Temperature (SMC)** | ✅ | `GPUTemp.kext` reading Blackwell THERM `0xAD0A90..A4` → SMC `TG0D` / `TG0P` | @Game-5040 (`gputemp-macos`) |
| **Shutdown with USB Attached** | ✅ | `S5UsbKill.kext` (IOKit PM tree `systemWillShutdown` hook clearing xHCI PME + D3hot) | @Game-5040 (`s5usbkill-macos`) |
| **Battery & AC Adapter Status** | ✅ | `ECEnabler` + `SMCBatteryManager` + custom 8F06 `SSDT-AC.aml` (EC `0x40` bit0) | @xiaoyizpast |
| **Real CPU Name** | ✅ | `RestrictEvents` + `revpatch=sbvmm,cpuname` + `revcpu=1` + `ProcessorType=3841` | Acidanthera / @xiaoyizpast |
| **Trackpad / Keyboard / Ethernet / Cam** | ✅ | `VoodooI2C` (`-vi2c-force-polling`) + optional **[`voodooi2chid-amd-gpiopoll`](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)** (`vi2cgp=1`, **146.3 Hz / 0% drops / 17.6× less jitter**, [guide](docs/TOUCHPAD-146HZ-GPIOPOLL.md)) + `VoodooPS2` + `RealtekRTL8111` + native UVC | VoodooI2C / @Game-5040 / Acidanthera / Mieze |
| **Clamshell Mode** | ✅ | `tools/clamshell/` daemon (prevents sleep & turns off internal panel backlight on lid close) | @xiaoyizpast |
| **S3 Sleep** | ❌ | Firmware advertises Modern Standby (S0ix) only; no hardware S3 | Firmware limitation |
| **AMD iGPU / Hybrid Mode** | ❌ | Disabled via `disable-gpu`; set BIOS MUX to **Discrete** | Hardware / driver limitation |
| **H.264 HW Decode** | ❌ | HEVC HW decode works; H.264 unsupported in NullMoth 3.4.1 | NullMoth driver limitation |

## 2. Turnkey Double-Click GUI Installers (Rebuilt from Scratch for v2.0.0)

Legacy scripts (`tools/windows/get-efi.ps1` and `tools/macos/get-efi.sh`) are officially **Deprecated**. See **[installer/README.md](installer/README.md)** for full details.

- **Windows (Zero CLI, Zero Python)**: Extract this repository and double-click:
  - **`installer\windows\安装与制作EFI（双击运行）.bat`**
  - Launches a native Windows Forms wizard with automatic 8F06 & USB detection, smart mirror fallback, automatic random `MacBookPro16,2` SMBIOS generation, non-destructive ESP updates (auto-backups full ESP, preserves `\EFI\Microsoft`), and HP `bootmgfw` safe shim mode.
- **macOS (Native SwiftUI App — `Macos setup tool.app` v2.2.0)**: Download **`Macos-setup-tool-2.2.0-macos.dmg`** from [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases) or double-click **`installer/macos/Macos setup tool.app`**. Features 14-item Health & Anti-Pitfall Radar, **Multi-OS Auto-Detection & OpenCore Boot Entries** (auto-detects Windows `bootmgfw-orig.efi`/`bootmgfw.efi` & Ubuntu/Linux with exact UEFI DevicePaths; preserves existing `Misc.Entries`, AWDL Wi-Fi, `UTBMap`, and real SMBIOS), One-Click Full Setup (bundles `Zfan 3.2.0`), and One-Click Rollback. See **[installer/README.md](installer/README.md)**.
- Standalone **Zfan 3.2.0** (`Zfan-3.2.0-macos.dmg`) is available on [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases).

## 3. Repository Structure

```text
Hackintosh-OMEN-8f06/
├── installer/                   # [NEW] Turnkey double-click GUI wizards for Windows & macOS (v2.0.0)
├── boards/8F06/                 # OpenCore 1.0.9 EFI template, ACPI & SSDT-AC source
├── zfan/                        # Zfan 3.2.0 (G-Helper UI + multi-GPU auto-detect + ECFanPMIO.kext + DMG)
├── mic/                         # Built-in dual mic driver (Game-5040/acp6x-pdm-macos, MIT)
├── audio/                       # 10-band speaker EQ (BlackHole + CamillaDSP)
├── drivers/                     # Integrated MIT driver source repos (s5usbkill, gputemp, continuity-camera-caps, sidecar-fit-macos)
├── tools/                       # 11 utility toolkits (display-hidpi, hidpi BAR1/cache fixes, brightness, s5usb, clamshell, wifi, etc.)
├── docs/                        # Complete 22-section install guide + deep-dive technical reports (bilingual)
├── snippets/                    # OpenCore config.plist reference snippets
├── wifi-menu/                   # Archived menu bar Wi-Fi client for macOS 26.0
├── CREDITS.md                   # Dedicated per-module attribution & authorship matrix
├── STATUS.md / DRIVERS.md / PITFALLS-2.md / LICENSES.md / CHANGELOG.md / DISCLAIMER.md
```

## 4. Essential Pitfalls Quick Reference

1. **Do NOT in-place upgrade macOS 15 → 26**: Always create a fresh APFS volume and clean-install macOS 26.7.3 (see [docs/INSTALL-GUIDE-8F06.md](docs/INSTALL-GUIDE-8F06.md) Section 1).
2. **240Hz stutter / Electron flicker / Blender crash / RTX 5070 12 GB slow paging**: Keep clean `/Library/GPUBundles/nvmtl/nvrm610.conf` (no `NVMTL_TILE_SHADING=1`, no sync flags, lock `NVMTL_FC_SPEC=0`), do **not** enable `nvfbvrr=1`, run `sudo bash tools/display-hidpi/install.sh`, and use Zfan's `nvmtl-boost`. **RTX 5070 12 GB users**: run `sudo bash tools/hidpi/test-bar1-16g.sh apply` + `sudo bash tools/hidpi/tune-nvrm-conf.sh apply` (16 GB `static-bar1`, **`10.5 → 153.8 fps`**) and `bash tools/hidpi/antigravity-smooth.sh install`. See **[docs/DISPLAY-SMOOTHNESS-240HZ.md](docs/DISPLAY-SMOOTHNESS-240HZ.md)** & **[docs/RTX5070-12GB-BAR1-STATIC-FIX.md](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)**.
3. **Reboot on shutdown with USB attached**: ACPI `_PTS` is not called by macOS on board 8F06; v2.0.0 includes `S5UsbKill.kext` (IOKit PM tree hook) to fix it cleanly.
4. **Bluetooth `Address: NULL`**: Enforce load order `WTLWireless` → `Native` → `Bt` → `BlueToolFixup` → `LegionBtFix` → `BtLeDlFix` → `BtRpaFix` with exact 14-byte zero `bluetoothInternalControllerInfo` in NVRAM.
5. **Silent mic in Chrome / Zoom / WeChat**: Grant TCC permission via `1401 → Tools → Microphone and camera → Allow an app...`.
6. **Stuck at `EB|LOG:EXITBS:START`**: Keep both `DevirtualiseMmio` and `SetupVirtualMap` set to `true` on AM5.

---

<a id="简体中文"></a>

# HP OMEN 16（主板 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070）· macOS 26 Tahoe

> **联合维护项目**：本仓库现已正式合并 **[@xiaoyizpast/Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06)** 与 **[@Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)**（完整保留双方 Git 提交历史与 MIT 许可），并由 **@xiaoyizpast** 与 **@Game-5040** 共同维护。
>
> **不是通用 EFI**，专用于 **HP OMEN 16 / HyperX OMEN PRO 16（主板 ID `8F06`，子系统 `103c:8f06`）**。其他机型请勿直接套用。

[🪄 Windows/macOS 双击懒人安装向导](installer/README.md) · [🧾 各模块方案归属表单](CREDITS.md) · [📘 22 节完整实战与踩坑长文](docs/INSTALL-GUIDE-8F06.md) · [📚 文档总索引](docs/README.md) · [🌀 Zfan 3.2.0 控制中心](zfan/README.md)

## 核心环境与双机型验证

| 项目 | 实测配置（双维护者机型均已跑通） |
|---|---|
| 机型 / 主板 | **HP HyperX OMEN PRO 16 / HP OMEN 16-ap1xxx**（主板 `8F06`，`pci103c,8f06`） |
| 处理器 | AMD Ryzen 9 9955HX（16 核 32 线程，Zen 5 Fire Range；关于本机已显示真实名称） |
| 独立显卡 | **NVIDIA GeForce RTX 5060 Laptop (`0x2D19`)** & **RTX 5070 Laptop (`0x2D18`)** · NullMoth **3.4.1** (Metal 4，MUX 设为独显直连) |
| 内置屏幕 | 16" `2560×1600 @ 240Hz` eDP（完整解锁 `1440×900`..`2048×1280` 240Hz Retina HiDPI） |
| 无线 / 蓝牙 | MediaTek MT7925（PCI `14C3:7925` / USB `0E8D:8C38`）· `WTLWireless 0.15.5` + 连续互通蓝牙栈 |
| 声卡 / 麦克风 | Realtek ALC245（`NMXAudio` + 可选 10 段 EQ）+ AMD ACP6x PDM 内置双麦阵列（支持 Siri） |
| 系统 / 引导 | **macOS 26.7.3 Tahoe (`25G342`)** / Darwin `25.6.0` · OpenCore **1.0.9** · SMBIOS `MacBookPro16,2` |

> ⚠️ **使用前请务必阅读 [DISCLAIMER.md](DISCLAIMER.md) 与 [LICENSES.md](LICENSES.md)**。本仓库不含任何闭源 NVIDIA 驱动或 GPL 驱动二进制（`boards/8F06/EFI/OC/Kexts/` 为空），所有第三方驱动均由安装向导在你的机器上从上游官方 Release 实时拉取。
>
> 💬 **QQ 交流群**：`1109117425`（问题反馈、EFI 交流）

## 一、完整硬件与功能支持矩阵（v2.0.0）

> 每一项实现方案的具体原创作者与上游出处，请见独立表单 **[CREDITS.md](CREDITS.md)**。

| 功能模块 | 状态 | 实现方案 | 主要来源 |
|---|---|---|---|
| **引导与多系统** | ✅ | OpenCore 1.0.9，支持 Windows 双系统（含 HP 固件 `bootmgfw` 安全占位模式）与 Ubuntu 三系统 | @xiaoyizpast & @Game-5040 |
| **显卡 Metal 4** | ✅ | NullMoth NVIDIA 驱动 **3.4.1**（通过 [1401](https://github.com/nullmoth/1401) 安装，保持默认干净 `nvrm610.conf` 或使用 `tools/hidpi/tune-nvrm-conf.sh` 写入安全缓存） | NullMoth |
| **内屏 240Hz + HiDPI & 12 GB 显存分页根治** | ✅ | Apple Retina Display Override（`tools/display-hidpi/`）+ `nvfbhidpi=1 nvfbdsr=1`（移除 `nvfbvrr=1` 根治 Electron 闪烁）；**RTX 5070 12 GB**：可选 16 GB Static BAR1（`tools/hidpi/test-bar1-16g.sh`，**页表提速 13.0×**）+ 安全缓存（锁 `NVMTL_FC_SPEC=0`，**`10.5 → 153.8 fps`**）+ Antigravity 防显存风暴启动器（见[文档](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)） | @xiaoyizpast & @Game-5040 |
| **硬件背光 + 重启记忆** | ✅ | `nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon | @Game-5040 / Acidanthera |
| **Wi-Fi (MT7925)** | ✅ | `WTLWireless 0.15.5` 原生 macOS 菜单前端（`mtkfe=native mtknativeif=1`），含 5 GHz 热点支持 | watchthelight-labs |
| **蓝牙 & 连续互通全家桶** | ✅ | `WTLWirelessBt` + `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + 纯净上游 AWDL（PR #17 `awdl-full-test`，已移除本地 31/32 补丁）：**AirDrop 双向（30–45 MB/s）、通用控制、Apple Watch 解锁、有线/无线 Sidecar（NullMoth 3.4.1 硬件 NVENC HEVC 420 满帧 60 fps + `sidecar-fit-macos` 全屏/边栏/触控栏自愈守护）、连续互通相机特效与无线桌上视角（`continuity-camera-caps` v1.1 进程白名单版）** | KSLengYu / @Game-5040 / @xiaoyizpast |
| **内置双麦阵列 & Siri** | ✅ | `ACPCapture.kext` (ACP6x PDM DMA) + `ACPMicPlugin.driver`（含 `'imic'` 控件支持 Siri） | @Game-5040 (`acp6x-pdm-macos`) |
| **扬声器输出 & EQ** | ✅ | `NMXAudio` 原生输出 + 可选 BlackHole 2ch + CamillaDSP 10 段系统级均衡器 (`audio/`) | @xiaoyizpast / NullMoth |
| **风扇 / 限频 / 功耗墙 / 遥测** | ✅ | **Zfan 3.2.0** + `ECFanPMIO.kext`（G-Helper 风格面板、自动识别 RTX 5060/5070/5070 Ti/5080/5090 与真实显存、CPPC 频率上限、EC `0x37/0x38` 功耗墙、NVRM 免 root 实时频率/P-State、双传感器温控曲线、电池整机功耗、`nvmtl-boost` 电源联动、后台 0.0% 空闲 CPU） | @xiaoyizpast |
| **GPU 温度 (SMC)** | ✅ | `GPUTemp.kext` 直读 Blackwell THERM `0xAD0A90..A4`，发布标准 SMC `TG0D`/`TG0P` | @Game-5040 (`gputemp-macos`) |
| **关机断电（插 USB 不重启）** | ✅ | `S5UsbKill.kext`（挂入 IOKit PM 树 `systemWillShutdown` 清 xHCI PME 并置 D3hot） | @Game-5040 (`s5usbkill-macos`) |
| **电池与交流电状态** | ✅ | `ECEnabler` + `SMCBatteryManager` + 8F06 专用 `SSDT-AC.aml`（读 EC `0x40` bit0） | @xiaoyizpast |
| **真实 CPU 名称** | ✅ | `RestrictEvents` + `revpatch=sbvmm,cpuname` + `revcpu=1` + `ProcessorType=3841` | Acidanthera / @xiaoyizpast |
| **触控板 / 键盘 / 有线网 / 摄像头** | ✅ | `VoodooI2C`（`-vi2c-force-polling`）+ 可选 **[`voodooi2chid-amd-gpiopoll`](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)**（`vi2cgp=1`，**146.3 Hz / 0 丢帧 / 主机抖动降 17.6×**，见[文档](docs/TOUCHPAD-146HZ-GPIOPOLL.md)）+ `VoodooPS2` + `RealtekRTL8111` + 原生 UVC | VoodooI2C / @Game-5040 / Acidanthera / Mieze |
| **合盖外屏模式** | ✅ | `tools/clamshell/` 守护（外接屏合盖禁休眠并自动熄内屏背光） | @xiaoyizpast |
| **S3 睡眠** | ❌ | 主板固件仅声明 Modern Standby (S0ix)，无硬件 S3 | 硬件固件限制 |
| **AMD 核显 / 混合输出** | ❌ | 已 `disable-gpu` 屏蔽；BIOS 请切为 **Discrete (独显直连)** 模式 | 硬件 / 驱动限制 |
| **H.264 硬解** | ❌ | NullMoth 3.4.1 支持 HEVC 硬解，暂不支持 H.264 硬解 | NullMoth 驱动限制 |

## 二、全新双击懒人部署方式（Windows & macOS 全图形化向导）

v2.0.0 **彻底从零重构了 Windows 与 macOS 双端安装及完善程序**（原 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 已正式标记 **已弃用**），全程图形化、零命令行、国内镜像自动容错、绝不破坏 Windows/Ubuntu 引导。详细说明见 **[installer/README.md](installer/README.md)**。

- **Windows 端（双击图形向导，零 Python / 零命令行）**：解压本仓库后直接双击 **`installer\windows\安装与制作EFI（双击运行）.bat`**，支持自动检测 8F06 硬件与 U 盘、桌面生成 / 直写 U 盘 / 非破坏性写本机 ESP（自动整盘备份，100% 保留 `\EFI\Microsoft`）/ HP `bootmgfw` 安全兼容模式、国内镜像容错与自动随机 SMBIOS。
- **macOS 端（原生 SwiftUI 图形界面 App：`Macos setup tool.app` v2.2.0）**：从 [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases) 下载 **`Macos-setup-tool-2.2.0-macos.dmg`** 拖入「应用程序」或直接双击仓库内 **`installer/macos/Macos setup tool.app`**。内置 14 项体检与防闪烁雷达、**全盘多操作系统检测并自动写入 OpenCore 引导项**（精确推导 Windows `bootmgfw-orig.efi`/`bootmgfw.efi` 与 Ubuntu/Linux 的 UEFI DevicePath，100% 保留原有 `Misc.Entries`、AWDL 网卡、`UTBMap` 与真实 SMBIOS）、一键部署（内置 `Zfan 3.2.0`）与一键回滚。详见 **[installer/README.md](installer/README.md)**。
- 独立图形安装包 **`Zfan-3.2.0-macos.dmg`** 可从 [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases) 直接下载。

## 三、关键避坑速查（必看）

1. **不要从 macOS 15 原地升级到 26**：保留原卷并新建 APFS 卷全新安装 26.7.3，详见 [`docs/INSTALL-GUIDE-8F06.md`](docs/INSTALL-GUIDE-8F06.md) 第一节。
2. **240Hz 掉帧 / Electron 闪烁 / Blender 闪退 / RTX 5070 12 GB 显存分页慢**：保持 `/Library/GPUBundles/nvmtl/nvrm610.conf` 干净配置（不开启 `NVMTL_TILE_SHADING=1` 或同步锁帧项，锁定 `NVMTL_FC_SPEC=0`），不在 `boot-args` 开 `nvfbvrr=1`，运行 `sudo bash tools/display-hidpi/install.sh` 并在 Zfan 开启 `nvmtl-boost`。**RTX 5070 12 GB 用户**：运行 `sudo bash tools/hidpi/test-bar1-16g.sh apply` + `sudo bash tools/hidpi/tune-nvrm-conf.sh apply`（16 GB `static-bar1`，**`10.5 → 153.8 fps`**）并安装 `bash tools/hidpi/antigravity-smooth.sh install`。完整指南见 **[docs/DISPLAY-SMOOTHNESS-240HZ.md](docs/DISPLAY-SMOOTHNESS-240HZ.md)** 与 **[docs/RTX5070-12GB-BAR1-STATIC-FIX.md](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)**。
3. **接 USB 关机变重启**：8F06 上 macOS 不调用 ACPI `_PTS`，v2.0.0 默认集成 `S5UsbKill.kext` 彻底根治。
4. **蓝牙 `Address: NULL`**：严格保持 `WTLWireless` → `Native` → `Bt` → `BlueToolFixup` → `LegionBtFix` → `BtLeDlFix` → `BtRpaFix` 顺序，NVRAM `bluetoothInternalControllerInfo` 精确 14 字节零值。
5. **第三方 App 录内置麦无声**：在 `1401 → Tools → Microphone and camera → Allow an app...` 授予 TCC 麦克风权限。
6. **卡 `EB|LOG:EXITBS:START`**：AM5 平台 `DevirtualiseMmio` 与 `SetupVirtualMap` 必须保持 `true`。
