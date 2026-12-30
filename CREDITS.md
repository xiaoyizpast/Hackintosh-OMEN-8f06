[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Project Attribution & Authorship Matrix (CREDITS)

This repository is officially co-maintained by **[@xiaoyizpast](https://github.com/xiaoyizpast)** (HP HyperX OMEN PRO 16 · Board `8F06` · Ryzen 9 9955HX + RTX 5060) and **[@Game-5040](https://github.com/Game-5040)** (HP OMEN 16-ap1xxx · Board `8F06` · Ryzen 9 9955HX + RTX 5070).

To give transparent credit to every original author and upstream project, the tables below list the exact implementation source, original author, upstream repository, and license for every component in this repository.

## 1. Co-Maintainer & Original Modules

| Category | Module / Feature | Path in Repo | Implementation Summary | Original Author / Credit | Source Repository | License |
|---|---|---|---|---|---|---|
| **EFI & Boot** | OpenCore 1.0.9 Config & Board 8F06 Baseline | [`boards/8F06/EFI/`](boards/8F06/EFI/) | AM5 Zen 5 kernel patches, Quirks, NVRAM, multi-boot & `config.plist` v2.0.0 baseline | **@xiaoyizpast** & **@Game-5040** | `Hackintosh-OMEN-8f06` + `hackintosh-hp-8f06-macos26` | MIT |
| **Power / ACPI** | AC Adapter & Charging Status (`SSDT-AC`) | [`boards/8F06/SSDT-AC/`](boards/8F06/SSDT-AC/) | Reads EC RAM `0x40` bit0 with `_PSR→XPSR` & `_Q20→XQ20` renames | **@xiaoyizpast** (verified by **@Game-5040**) | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Fan & Power** | `ECFanPMIO.kext` Kernel Driver | [`zfan/kext/`](zfan/kext/) | Direct HP 8F06 EC fan (`0x62/0x34/0x35`), CPU power limit (`0x37 OSPL / 0x38 OSPT`), all-core AMD CPPC `MSR 0xC00102B3`, RAPL & APERF/MPERF | **@xiaoyizpast** (architecture audit & safety recommendations by **@Game-5040**) | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Fan & Power** | **Zfan 3.2.0** Control Center | [`zfan/`](zfan/) | G-Helper-style SwiftUI app, sliders for CPPC/PL/fan curves, auto-detects RTX 5060–5090, rootless NVRM RTX 50 clocks & P-State, battery total power, `nvmtl-boost` AC/battery auto-switch, self-check, logs & DMG | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Built-in Mic** | `ACPCapture.kext` + `ACPMicPlugin.driver` | [`mic/`](mic/) | AMD ACP6x/6.3 PDM DMA kext + CoreAudio HAL plugin (HPF/AGC/gate + Siri `'imic'` control) | **@Game-5040** | [Game-5040/acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos) | MIT |
| **Shutdown Fix** | `S5UsbKill.kext` & Diagnostics | [`drivers/s5usbkill-macos/`](drivers/s5usbkill-macos/) & [`tools/s5usb/`](tools/s5usb/) | Proved macOS skips ACPI `_PTS` on 8F06; hooks IOKit PM tree `systemWillShutdown` to clear xHCI `PME_En/PME_Status` & enter D3hot | **@Game-5040** | [Game-5040/s5usbkill-macos](https://github.com/Game-5040/s5usbkill-macos) | MIT |
| **GPU Temp** | `GPUTemp.kext` (Blackwell THERM → SMC) | [`drivers/gputemp-macos/`](drivers/gputemp-macos/) | Reads NVIDIA RTX 50 Blackwell THERM `0xAD0A90..A4` and publishes SMC `TG0D` / `TG0P` | **@Game-5040** (with Acidanthera Lilu/VirtualSMC SDK headers) | [Game-5040/gputemp-macos](https://github.com/Game-5040/gputemp-macos) | MIT (+ BSD-3-Clause vendor) |
| **Continuity Camera** | Camera Effects & Wireless Desk View Shim (v1.1) | [`drivers/continuity-camera-caps/`](drivers/continuity-camera-caps/) | Userspace process-allowlisted `caps.dylib` + synchronous Metal pre-init for NullMoth 3.4.1 NVENC; unlocks Continuity Camera, effects & Wireless Desk View | **@Game-5040** | [Game-5040/continuity-camera-caps](https://github.com/Game-5040/continuity-camera-caps) | MIT |
| **Sidecar Display Fit** | Sidecar Virtual Display HiDPI & Blur-Lock Watcher (`sidecar-fit`) | [`drivers/sidecar-fit-macos/`](drivers/sidecar-fit-macos/) | Faceless AppKit `--watch` LaunchAgent automatically fixing Sidecar `2560×1440` letterboxing and `1x1 bounds` permanent blur across Full Screen, Sidebar & Touch Bar | **@Game-5040** | [Game-5040/sidecar-fit-macos](https://github.com/Game-5040/sidecar-fit-macos) | MIT |
| **Display 240Hz** | 2560×1600@240Hz + Scaled Retina HiDPI | [`tools/display-hidpi/`](tools/display-hidpi/) | Auto-detects panel EDID to generate Retina Display Override (`1440×900`..`2048×1280` @ 240Hz) and resolves Dock/Stage Manager/Electron flicker pitfalls | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **12 GB VRAM BAR1 & HiDPI Tuning** | RTX 5070 12 GB Static BAR1, Safe Caches, Icon Fix & Antigravity Launcher | [`tools/hidpi/`](tools/hidpi/) & [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](docs/RTX5070-12GB-BAR1-STATIC-FIX.md) | 16 GB Static BAR1 (`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`, 13.0× faster VA ops), safe `nvrm610.conf` caches with `NVMTL_FC_SPEC=0` (`10.5 → 153.8 fps`), macOS 26 blank icon fixer, Antigravity anti-VRAM-storm launcher (-99% allocs) & 5 s HiDPI probe | **@Game-5040** (portability cleanup by @xiaoyizpast) | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |
| **Backlight** | Backlight Persistence Daemon | [`tools/brightness/`](tools/brightness/) | `bl`/`bw`/`ds` zero-fork watchdog & early boot restore LaunchDaemon | **@Game-5040** | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |
| **Speaker EQ** | BlackHole + CamillaDSP 10-Band EQ | [`audio/`](audio/) | System-wide 10-band EQ approximating DTS:X Ultra tuning | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Clamshell** | Lid-Close External Display Daemon | [`tools/clamshell/`](tools/clamshell/) | Disables sleep on lid close & turns off internal panel backlight | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Wi-Fi Menu** | `WiFi Menu.app` (macOS 26.0 Fallback) | [`wifi-menu/`](wifi-menu/) & [`tools/wifimenu/`](tools/wifimenu/) | Menu bar client for non-native `MtkWlan` builds | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Utilities** | Verbose boot toggle, OC debug/release, picker tidy, I2C polling fix, HID diag, display mode enumerator, Wi-Fi CLI | [`tools/boot-verbose/`](tools/boot-verbose/), [`oc-debug/`](tools/oc-debug/), [`oc-fixes/`](tools/oc-fixes/), [`oc-picker-tidy/`](tools/oc-picker-tidy/), [`vi2c-patch/`](tools/vi2c-patch/), [`hidpi/`](tools/hidpi/), [`wifi/`](tools/wifi/) | Day-to-day maintenance & troubleshooting scripts (hardcoded paths sanitized during merge) | **@Game-5040** (portability cleanup by @xiaoyizpast) | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |
| **Turnkey Installers** | Double-Click Win & macOS GUI Wizards | [`installer/`](installer/), [`fetch-kexts.py`](fetch-kexts.py), [`tools/kexts.json`](tools/kexts.json) | Built-from-scratch Windows WinForms wizard & macOS native dialog assistant with mirror fallback, non-destructive ESP writer, HP `bootmgfw` shim, auto SMBIOS, health check & rollback | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Technical Docs** | 22-Section Complete Guide + Deep-Dive Reports + `snippets/` | [`docs/`](docs/) & [`snippets/`](snippets/) | Clean install 15→26, Ubuntu triple-boot, I2C polling analysis, RTX 5070 BAR1 root-cause report, AWDL logs & Zfan audit | **@Game-5040** | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |

## 2. Upstream Open-Source & Third-Party Drivers

> Third-party kexts and binaries are fetched directly from their official upstream releases on the user's machine; no GPL or proprietary binaries are redistributed in this repository.

| Category | Component | Function | Upstream Author / Org | Official Repo | License |
|---|---|---|---|---|---|
| **Bootloader** | OpenCorePkg (1.0.9) | UEFI bootloader & ACPI/kernel injector | Acidanthera | [acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) | BSD-3-Clause |
| **GPU Acceleration** | NullMoth NVIDIA Driver (3.4.1) + 1401 + `nvmtl-boost` | RTX 50 Metal 4 acceleration, backlight, `NMXAudio`, GPU boost daemon | NullMoth | [nullmoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) / [nullmoth/1401](https://github.com/nullmoth/1401) | Upstream |
| **Wireless Core** | `WTLWireless.kext` (0.15.5) | MT7925 Wi-Fi + native macOS menu + BT firmware loader | watchthelight-labs | [watchthelight-labs/WTLWireless](https://github.com/watchthelight-labs/WTLWireless) | ISC |
| **AWDL & Continuity** | `WTLWireless` PR #17 AWDL, `LegionBtFix`, `BtLeDlFix`, `BtRpaFix`, `SidecarFix-NV` | AirDrop (`awdl0`/`llw0`), Universal Control, Sidecar, Apple Watch BLE RPA & BT compatibility fixes | **KSLengYu** | [KSLengYu/WTLWireless](https://github.com/KSLengYu/WTLWireless) · [Legion5Pro-2025-Hackintosh](https://github.com/KSLengYu/Legion5Pro-2025-Hackintosh) · [BtRpaFix-kext](https://github.com/KSLengYu/BtRpaFix-kext) · [SidecarFix-NV](https://github.com/KSLengYu/SidecarFix-NV) | MIT / Upstream |
| **Bluetooth Base** | `BlueToolFixup.kext` (BrcmPatchRAM) | Non-Apple Bluetooth stack support on macOS 26 | Acidanthera | [acidanthera/BrcmPatchRAM](https://github.com/acidanthera/BrcmPatchRAM) | GPL-2.0 |
| **Core Kext Stack** | `Lilu`, `VirtualSMC`, `SMCBatteryManager`, `WhateverGreen`, `BrightnessKeys`, `NVMeFix`, `RestrictEvents`, `VoodooPS2` | Core patching, SMC, battery, graphics utils, hotkeys, NVMe, CPU name, keyboard | Acidanthera | [github.com/acidanthera](https://github.com/acidanthera) | BSD-3-Clause / GPL-2.0 |
| **AMD / AMFI** | `AMFIPass`, `AppleMCEReporterDisabler`, AMD Vanilla Patches | AMFI compatibility, disable Intel MCE, Zen 5 kernel patches | dhinakg / Dortania / AMD-OSX | [OpenCore-Legacy-Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher) · [AMD_Vanilla](https://github.com/AMD-OSX/AMD_Vanilla) | BSD-3-Clause |
| **EC Enabler** | `ECEnabler.kext` | Multi-byte EC field reads without DSDT splitting | 1Revenger1 | [1Revenger1/ECEnabler](https://github.com/1Revenger1/ECEnabler) | BSD-3-Clause |
| **Trackpad** | `VoodooI2C` + `VoodooI2CHID` | Synaptics `SYNA3533` I2C multi-touch trackpad | VoodooI2C Team | [VoodooI2C/VoodooI2C](https://github.com/VoodooI2C/VoodooI2C) | GPL-3.0 |
| **Trackpad 146 Hz Fix** | `voodooi2chid-amd-gpiopoll` | AMD GPIO pin 8 level-gated polling + hardware `Scan Time` TS (`vi2cgp=1`, 146.3 Hz / 0% drops, external repo) | **@Game-5040** (derivative of VoodooI2C) | [Game-5040/voodooi2chid-amd-gpiopoll](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll) | GPL-3.0 |
| **Ethernet** | `RealtekRTL8111.kext` | Realtek Gigabit Ethernet | Mieze | [Mieze/RTL8111_driver_for_OS_X](https://github.com/Mieze/RTL8111_driver_for_OS_X) | GPL-2.0 |
| **USB Mapping** | `USBToolBox` + `UTBDefault` | USB port map engine | USBToolBox | [USBToolBox/kext](https://github.com/USBToolBox/kext) | BSD-3-Clause |
| **Audio DSP** | BlackHole 2ch / CamillaDSP | Virtual loopback & 10-band DSP EQ | ExistentialAudio / HEnquist | [BlackHole](https://github.com/ExistentialAudio/BlackHole) · [CamillaDSP](https://github.com/HEnquist/CamillaDSP) | GPL-3.0 |

---

<a id="简体中文"></a>

# 项目各部分实现方案与作者归属表单（CREDITS）

本仓库由 **[@xiaoyizpast](https://github.com/xiaoyizpast)**（HP HyperX OMEN PRO 16 · 8F06 · Ryzen 9 9955HX + RTX 5060）与 **[@Game-5040](https://github.com/Game-5040)**（HP OMEN 16-ap1xxx · 8F06 · Ryzen 9 9955HX + RTX 5070）联合合并与共同维护。

为清晰尊重每一位原创开发者与上游贡献者的成果，下表逐项列出本仓库**每一个模块、驱动、工具与文档的实现方案来源、原创作者、上游仓库及许可证**。

## 一、核心维护者联合共建与自研模块

| 分类 | 模块 / 功能 | 仓内路径 | 实现方案简述 | 原创作者 / 归属 | 原始来源仓库 | 许可证 |
|---|---|---|---|---|---|---|
| **EFI 与引导** | OpenCore 1.0.9 主配置与主板 8F06 适配 | [`boards/8F06/EFI/`](boards/8F06/EFI/) | AM5 Zen 5 内核补丁、Quirks、NVRAM、多系统配置与 `config.plist` v2.0.0 黄金基线 | **@xiaoyizpast** & **@Game-5040** 联合整合并实机验证 | `Hackintosh-OMEN-8f06` + `hackintosh-hp-8f06-macos26` | MIT |
| **电源 / ACPI** | 交流电与充电状态修正 (`SSDT-AC`) | [`boards/8F06/SSDT-AC/`](boards/8F06/SSDT-AC/) | 改读 EC RAM `0x40` bit0，配合 `_PSR→XPSR`、`_Q20→XQ20` 重命名解决插电显示电池 | **@xiaoyizpast** 原创编写，**@Game-5040** 实机复用验证 | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **风扇与功耗** | `ECFanPMIO.kext` 内核驱动 | [`zfan/kext/`](zfan/kext/) | 直读/写 HP 8F06 EC（风扇 `0x62/0x34/0x35`、CPU 功耗墙 `0x37 OSPL / 0x38 OSPT`）+ 全核写 AMD CPPC `MSR 0xC00102B3` + RAPL/APERF-MPERF | **@xiaoyizpast** 原创（**@Game-5040** 提供架构复用评估与安全加固建议） | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **风扇与功耗** | **Zfan 3.2.0** 菜单栏控制中心 | [`zfan/`](zfan/) | G-Helper 风格 SwiftUI 界面、自动识别 RTX 5060–5090、拉条调频/功耗/风扇曲线、NVRM 免 root 读取 RTX 50 实时核心/显存频率与 P-State、电池整机功耗、`nvmtl-boost` 电源联动、环境自检、日志与 DMG 打包 | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **内置麦克风** | `ACPCapture.kext` + `ACPMicPlugin.driver` | [`mic/`](mic/) | 自研 AMD ACP6x/6.3 PDM DMA 内核驱动 + CoreAudio HAL 插件（含高通/AGC/门限与 Siri `'imic'` 控件） | **@Game-5040** | [Game-5040/acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos) | MIT |
| **关机断电** | `S5UsbKill.kext` + 诊断工具集 | [`drivers/s5usbkill-macos/`](drivers/s5usbkill-macos/) & [`tools/s5usb/`](tools/s5usb/) | 证实 8F06 上 macOS 不调用 ACPI `_PTS`，改用 IOKit PM 树 `systemWillShutdown` 钩子清 xHCI `PME_En/PME_Status` 并置 D3hot，彻底修复插 USB 关机变重启 | **@Game-5040** | [Game-5040/s5usbkill-macos](https://github.com/Game-5040/s5usbkill-macos) | MIT |
| **GPU 温度** | `GPUTemp.kext`（Blackwell THERM → SMC） | [`drivers/gputemp-macos/`](drivers/gputemp-macos/) | 读取 NVIDIA RTX 50 系列 Blackwell THERM 寄存器 `0xAD0A90..A4`，通过 VirtualSMC 发布标准 `TG0D` / `TG0P` 键 | **@Game-5040**（引用 Acidanthera Lilu/VirtualSMC SDK 头文件） | [Game-5040/gputemp-macos](https://github.com/Game-5040/gputemp-macos) | MIT (+ BSD-3-Clause vendor) |
| **连续互通相机** | 相机特效与无线桌上视角垫片 (`caps.dylib` v1.1) | [`drivers/continuity-camera-caps/`](drivers/continuity-camera-caps/) | 用户态进程白名单版 `caps.dylib` + NullMoth 3.4.1 Metal 同步预热，解锁 macOS 26 连续互通相机、人像/影室光特效与无线桌上视角 | **@Game-5040** | [Game-5040/continuity-camera-caps](https://github.com/Game-5040/continuity-camera-caps) | MIT |
| **随航虚拟屏自愈** | 随航 HiDPI 与 `1x1 bounds` 模糊死锁守护 (`sidecar-fit`) | [`drivers/sidecar-fit-macos/`](drivers/sidecar-fit-macos/) | 无界面 AppKit `--watch` 常驻守护，自动修复随航 `2560×1440` 黑边及切换边栏/触控栏时的永久模糊卡死（全屏/边栏/触控栏全适配） | **@Game-5040** | [Game-5040/sidecar-fit-macos](https://github.com/Game-5040/sidecar-fit-macos) | MIT |
| **内屏显示高刷** | 2560×1600@240Hz 真高刷 + 非整数 Retina HiDPI Override | [`tools/display-hidpi/`](tools/display-hidpi/) | 自动识别面板 EDID 生成 Apple Retina Override（解锁 1440×900..2048×1280@240Hz HiDPI），定位并解决同步锁帧、Dock 放大掉帧、台前调度掉帧与 `nvfbvrr=1`/Tile Shading 闪烁 | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **12 GB 显存 BAR1 与 HiDPI 调优** | RTX 5070 12 GB Static BAR1、安全缓存、图标修复与 Antigravity 启动器 | [`tools/hidpi/`](tools/hidpi/) & [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](docs/RTX5070-12GB-BAR1-STATIC-FIX.md) | 16 GB Static BAR1（`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`，页表提速 13.0×）、`nvrm610.conf` 安全缓存（锁 `NVMTL_FC_SPEC=0`，`10.5 → 153.8 fps`）、macOS 26 空白图标修复、Antigravity 防显存风暴启动器（-99% 分配）与 5 秒 HiDPI 探针 | **@Game-5040**（@xiaoyizpast 协助通用化清理） | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |
| **亮度持久化** | 硬件背光重启记忆 LaunchDaemon | [`tools/brightness/`](tools/brightness/) | `bl`/`bw`/`ds` 守护与开机恢复脚本，解决重启后背光归零/重置问题 | **@Game-5040** | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |
| **扬声器调音** | BlackHole + CamillaDSP 10 段系统级 EQ | [`audio/`](audio/) | 模拟 DTS:X Ultra 听感的 10 段均衡器自动路由与安装脚本 | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **合盖外屏** | 合盖熄内屏 + 防休眠守护 | [`tools/clamshell/`](tools/clamshell/) | 外接显示器合盖不休眠、自动熄灭内屏背光 | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Wi-Fi 辅助** | `WiFi Menu.app`（非原生前端菜单栏工具） | [`wifi-menu/`](wifi-menu/) & [`tools/wifimenu/`](tools/wifimenu/) | 适用于非原生 Wi-Fi 前端版本的菜单栏扫描/自动连接工具 | **@xiaoyizpast** | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **Wi-Fi / OC 工具** | 启动跑码开关、OC Debug/Release 切换、引导菜单整理、I2C 轮询修复、HID 诊断、显示模式枚举、热点排障 | [`tools/boot-verbose/`](tools/boot-verbose/)、[`tools/oc-debug/`](tools/oc-debug/)、[`tools/oc-fixes/`](tools/oc-fixes/)、[`tools/oc-picker-tidy/`](tools/oc-picker-tidy/)、[`tools/vi2c-patch/`](tools/vi2c-patch/)、[`tools/hidpi/`](tools/hidpi/)、[`tools/wifi/`](tools/wifi/) | 日常维护与排障脚手架（合入后已统一去除硬编码路径，兼容任意用户目录） | **@Game-5040**（@xiaoyizpast 协助通用化清理） | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |
| **懒人部署体系** | Windows & macOS v2.0.0 双击图形化一键部署与完善向导 | [`installer/`](installer/)、[`fetch-kexts.py`](fetch-kexts.py)、[`tools/kexts.json`](tools/kexts.json) | 全新从零构建的 Windows WinForms 图形向导（双击 `.bat`）与 macOS 原生弹窗完善向导（双击 `.command`）：国内镜像自动容错、非破坏性写 ESP、HP `bootmgfw` 占位、SMBIOS 自动生成/继承、全系统体检与一键备份回滚（旧 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 已弃用） | **@xiaoyizpast**（整合双方全套模块与 HP 8F06 固件实践） | [Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06) | MIT |
| **深度技术文档** | 22 节全新安装实战长文 + 连续互通/AWDL/RTX 5070 BAR1/Zfan 评估等专题报告 + `snippets/` | [`docs/`](docs/) & [`snippets/`](snippets/) | 从 macOS 15→26 迁移、Ubuntu 三系统、触控板轮询原理、RTX 5070 12 GB BAR1 攻关报告、AWDL 攻关日志到 Zfan 复用评审 | **@Game-5040** | [Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26) | MIT |

## 二、上游开源社区与第三方驱动归属

> 以下第三方内核扩展或用户态组件均由安装向导在用户本机直接从官方仓库拉取，**本仓库不直接分发其 GPL 或闭源二进制文件**。

| 分类 | 组件 / 驱动 | 实现功能 | 上游作者 / 组织 | 官方仓库 | 许可证 |
|---|---|---|---|---|---|
| **引导器** | OpenCorePkg (1.0.9) | UEFI 引导、ACPI/内核注入与配置框架 | Acidanthera | [acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) | BSD-3-Clause |
| **显卡加速** | NullMoth NVIDIA Driver (3.4.1) + 1401 + `nvmtl-boost` | NVIDIA RTX 50 系列 Metal 4 图形加速、硬件背光、`NMXAudio`、GPU 满频守护 | NullMoth | [nullmoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) / [nullmoth/1401](https://github.com/nullmoth/1401) | 见上游仓库 |
| **无线核心** | `WTLWireless.kext` (0.15.5) | MediaTek MT7925 Wi-Fi 核心 + 原生 macOS 菜单前端 + 蓝牙固件加载三合一 | watchthelight-labs | [watchthelight-labs/WTLWireless](https://github.com/watchthelight-labs/WTLWireless) | ISC |
| **AWDL 与连续互通** | `WTLWireless` PR #17 AWDL、`LegionBtFix`、`BtLeDlFix`、`BtRpaFix`、`SidecarFix-NV` | AirDrop (`awdl0`/`llw0`)、通用控制、无线/有线 Sidecar、Apple Watch BLE RPA 解锁与蓝牙兼容修复 | **KSLengYu (楞宇)** | [KSLengYu/WTLWireless](https://github.com/KSLengYu/WTLWireless) · [Legion5Pro-2025-Hackintosh](https://github.com/KSLengYu/Legion5Pro-2025-Hackintosh) · [BtRpaFix-kext](https://github.com/KSLengYu/BtRpaFix-kext) · [SidecarFix-NV](https://github.com/KSLengYu/SidecarFix-NV) | MIT / 上游协议 |
| **蓝牙框架** | `BlueToolFixup.kext` (BrcmPatchRAM) | 非原生蓝牙芯片 macOS 26 适配 | Acidanthera | [acidanthera/BrcmPatchRAM](https://github.com/acidanthera/BrcmPatchRAM) | GPL-2.0 |
| **内核补丁栈** | `Lilu`、`VirtualSMC`、`SMCBatteryManager`、`WhateverGreen`、`BrightnessKeys`、`NVMeFix`、`RestrictEvents`、`VoodooPS2` | 基础内核修补、SMC 模拟、电池、显示、亮度键、NVMe、真实 CPU 名称、键盘 | Acidanthera | [github.com/acidanthera](https://github.com/acidanthera) | BSD-3-Clause / GPL-2.0 |
| **AMD / 权限补丁** | `AMFIPass.kext`、`AppleMCEReporterDisabler.kext`、AMD Vanilla Patches | AMFI 兼容（macOS 26 / NullMoth）、禁用 Intel MCE、AMD Zen 5 内核补丁 | dhinakg / Dortania / AMD-OSX | [dortania/OpenCore-Legacy-Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher) · [AMD-OSX/AMD_Vanilla](https://github.com/AMD-OSX/AMD_Vanilla) | BSD-3-Clause |
| **EC 读取** | `ECEnabler.kext` | 免拆分读取多字节 EC 寄存器（电池电量/健康度） | 1Revenger1 | [1Revenger1/ECEnabler](https://github.com/1Revenger1/ECEnabler) | BSD-3-Clause |
| **触控板** | `VoodooI2C.kext` + `VoodooI2CHID.kext` | Synaptics `SYNA3533` I2C 多指手势触控板（轮询模式） | VoodooI2C Team | [VoodooI2C/VoodooI2C](https://github.com/VoodooI2C/VoodooI2C) | GPL-3.0 |
| **触控板 146 Hz 零丢帧补丁** | `voodooi2chid-amd-gpiopoll` | AMD GPIO pin 8 电平门控轮询 + 硬件 `Scan Time` 时间戳（`vi2cgp=1`，146.3 Hz 零丢帧，独立外部仓库） | **@Game-5040**（基于 VoodooI2C 修改） | [Game-5040/voodooi2chid-amd-gpiopoll](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll) | GPL-3.0 |
| **有线网卡** | `RealtekRTL8111.kext` | Realtek RTL8111 千兆有线网口 | Mieze | [Mieze/RTL8111_driver_for_OS_X](https://github.com/Mieze/RTL8111_driver_for_OS_X) | GPL-2.0 |
| **USB 映射** | `USBToolBox.kext` + `UTBDefault.kext` | USB 端口映射引擎 | USBToolBox | [USBToolBox/kext](https://github.com/USBToolBox/kext) | BSD-3-Clause |
| **音频辅助** | BlackHole 2ch / CamillaDSP | 虚拟声卡与 10 段实时 DSP 均衡器 | ExistentialAudio / HEnquist | [BlackHole](https://github.com/ExistentialAudio/BlackHole) · [CamillaDSP](https://github.com/HEnquist/CamillaDSP) | GPL-3.0 |
