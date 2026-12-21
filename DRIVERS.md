[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# HP OMEN 16 (8F06) Driver Manifest & Load Order (v2.0.0)

All drivers are managed by the single-source manifest [`tools/kexts.json`](tools/kexts.json) and fetched directly from their official upstream releases by [`installer/`](installer/README.md) or `./fetch-kexts.sh`. **`boards/8F06/EFI/OC/Kexts/` stays intentionally empty** (no GPL or proprietary binaries redistributed).

See **[CREDITS.md](CREDITS.md)** for full authorship and upstream repository links.

## 1. Strict OpenCore `Kernel → Add` Load Order (macOS 26.7.3)

| # | Kext | Purpose | Notes / Dependencies |
|---:|---|---|---|
| 1 | `Lilu.kext` | Core kernel patcher | **Must load first** |
| 2 | `AMFIPass.kext` | AMFI compatibility (`MinKernel 20.0.0`) | Pair with `-amfipassbeta` |
| 3 | `AppleMCEReporterDisabler.kext` | Disables Intel MCE (required on AMD) | Info.plist only (no binary) |
| 4 | `BrightnessKeys.kext` | ACPI brightness hotkeys | Pair with `nvrmacpibl=1` |
| 5 | `ECEnabler.kext` | Multi-byte EC field reads | Required for battery telemetry |
| 6 | `NVMeFix.kext` | NVMe power management | `MinKernel 18.0.0` |
| 7 | `RealtekRTL8111.kext` | Gigabit Ethernet | `v3.0.0+` |
| 8 | `RestrictEvents.kext` | Real CPU name & OTA compatibility | Pair with `revpatch=sbvmm,cpuname`, `revcpu=1` |
| 9 | `VirtualSMC.kext` | SMC emulation core | Must precede all SMC plugins |
| 10 | `SMCBatteryManager.kext` | Battery level & status | Pair with `SSDT-AC.aml` |
| 11 | `GPUTemp.kext` | RTX 50 Blackwell GPU temp → SMC `TG0D/TG0P` | Game-5040 (MIT), `MinKernel 25.0.0` |
| 12 | `USBToolBox.kext` + `UTBDefault.kext` | USB port map | Replace `UTBDefault` with your mapped `UTBMap.kext` |
| 13 | `VoodooI2C.kext` (with plugins) + `VoodooI2CHID.kext` | Synaptics `SYNA3533` I2C trackpad | Requires `-vi2c-force-polling`; optional **146 Hz zero-drop** upgrade (`vi2cgp=1`): [Game-5040/voodooi2chid-amd-gpiopoll](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll) (GPL-3.0) |
| 14 | `VoodooPS2Controller.kext` | Built-in keyboard (**disable its `VoodooInput`**) | Prevents conflict with VoodooI2C's `VoodooInput` |
| 15 | `WhateverGreen.kext` | General graphics patches | — |
| 16 | `WTLWireless.kext` → `WTLWirelessNative.kext` → `WTLWirelessBt.kext` | MT7925 Wi-Fi + native menu + BT firmware | **Main bundle must precede both plugins**; requires `mtkfe=native mtknativeif=1` |
| 17 | `BlueToolFixup.kext` | BrcmPatchRAM Bluetooth base | **Must load before the 3 BT patch kexts below** |
| 18 | `LegionBtFix.kext` → `BtLeDlFix.kext` → `BtRpaFix.kext` | MT7925 BT & Continuity BLE/RPA fixes | Enables AirDrop, Handoff & Apple Watch Unlock |
| 19 | `ACPCapture.kext` | AMD ACP6x PDM built-in dual mic | Game-5040 (MIT); pair with `mic/install.sh` HAL plugin |
| 20 | `S5UsbKill.kext` | Fixes reboot-on-shutdown with USB attached | Game-5040 (MIT), IOKit PM tree hook |
| 21 | `ECFanPMIO.kext` | HP 8F06 EC fan / power limit / CPPC cap | xiaoyizpast (MIT); pair with Zfan 3.1.1 |
| (opt) | `HoRNDIS.kext` | Android USB tethering | Disabled by default (`Enabled: false`) |

> `SMCLightSensor.kext` has been removed (board 8F06 has no ambient light sensor hardware; 0 instances).

## 2. Userspace & Out-of-EFI Components

| Component | Installation | Purpose |
|---|---|---|
| **NullMoth NVIDIA 3.4.1** | [nullmoth/1401](https://github.com/nullmoth/1401) | RTX 5060/5070 Metal 4 acceleration, `NMXAudio`, optional `nvmtl-boost` |
| **`ACPMicPlugin.driver`** | `sudo bash mic/install.sh` | CoreAudio HAL built-in dual mic plugin (incl. Siri `'imic'`) |
| **Zfan 3.1.1** | Releases DMG or `sudo bash zfan/setup.sh` | Fan / CPPC / EC PL / rootless NVRM GPU telemetry / GPU Boost |
| **240Hz HiDPI Display Override** | `sudo bash tools/display-hidpi/install.sh` | Unlocks `1440×900`..`2048×1280` @ 240Hz Retina scaling |
| **Backlight Persistence** | `sudo bash tools/brightness/install.sh` | LaunchDaemon saving & restoring panel brightness across reboots |
| **Continuity Camera Caps (v1.1)** | `bash drivers/continuity-camera-caps/src/install.sh` (no `sudo`) | Process-allowlisted `caps.dylib` + Metal pre-init; unlocks Continuity Camera, effects & Wireless Desk View |
| **Sidecar Display Fit Daemon** | `bash drivers/sidecar-fit-macos/src/install.sh` (no `sudo`, no reboot) | Faceless AppKit `--watch` daemon fixing Sidecar `2560×1440` letterboxing & Sidebar/Touch Bar `1x1 bounds` permanent blur |
| **Sidecar Hardware NVENC 420** | NullMoth 3.4.1 `NVMTL_NVENCVT=1` + `SidecarFix-NV` (`SIDECARFIX_MODE=420`, dynamic `*hevc*nvenc*` EncoderID) | Replaces CPU x264 with 60 fps Blackwell hardware HEVC 420 (~6 ms/frame, 0% drop) |
| **10-Band Speaker EQ** | `sudo bash audio/install.sh` | BlackHole 2ch + CamillaDSP 10-band EQ |

---

<a id="简体中文"></a>

# HP OMEN 16 (8F06) 驱动清单与加载顺序说明（v2.0.0）

所有驱动由统一清单 [`tools/kexts.json`](tools/kexts.json) 管理，通过 [`installer/`](installer/README.md) 图形向导或 `./fetch-kexts.sh` 直接从各项目官方源拉取，**本仓库 `boards/8F06/EFI/OC/Kexts/` 保持为空**（不分发 GPL 或闭源二进制）。

完整原作者署名与上游仓库链接见 **[CREDITS.md](CREDITS.md)**。

## 一、OpenCore `Kernel → Add` 严格加载顺序（macOS 26.7.3）

| 序号 | Kext | 作用 | 关键依赖 / 说明 |
|---:|---|---|---|
| 1 | `Lilu.kext` | 内核补丁核心框架 | **必须排第 1** |
| 2 | `AMFIPass.kext` | AMFI 兼容（`MinKernel 20.0.0`） | 配合 `-amfipassbeta` |
| 3 | `AppleMCEReporterDisabler.kext` | 屏蔽 Intel MCE（AMD 必需） | 纯 plist，无二进制 |
| 4 | `BrightnessKeys.kext` | ACPI 亮度快捷键 | 配合 `nvrmacpibl=1` |
| 5 | `ECEnabler.kext` | 多字节 EC 读取 | 电池信息依赖 |
| 6 | `NVMeFix.kext` | NVMe 电源管理 | `MinKernel 18.0.0` |
| 7 | `RealtekRTL8111.kext` | 千兆有线网卡 | `v3.0.0+` |
| 8 | `RestrictEvents.kext` | 真实 CPU 名称 & 系统更新兼容 | 配合 `revpatch=sbvmm,cpuname`、`revcpu=1` |
| 9 | `VirtualSMC.kext` | SMC 模拟核心 | 必须在所有 SMC 插件前 |
| 10 | `SMCBatteryManager.kext` | 电池电量与充放电信息 | 配合 `SSDT-AC.aml` |
| 11 | `GPUTemp.kext` | RTX 50 Blackwell GPU 温度 → SMC `TG0D/TG0P` | Game-5040 (MIT)，`MinKernel 25.0.0` |
| 12 | `USBToolBox.kext` + `UTBDefault.kext` | USB 端口映射 | 建议装机后替换为本机实测 `UTBMap.kext` |
| 13 | `VoodooI2C.kext`（含插件）+ `VoodooI2CHID.kext` | Synaptics `SYNA3533` 触控板 | 必须带 `-vi2c-force-polling`；可选 **146 Hz 零丢帧**升级（`vi2cgp=1`）：[Game-5040/voodooi2chid-amd-gpiopoll](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)（GPL-3.0） |
| 14 | `VoodooPS2Controller.kext` | 内置键盘（**禁用内部 `VoodooInput`**） | 避免与 VoodooI2C 的 `VoodooInput` 冲突 |
| 15 | `WhateverGreen.kext` | 通用图形修补工具 | — |
| 16 | `WTLWireless.kext` → `WTLWirelessNative.kext` → `WTLWirelessBt.kext` | MT7925 Wi-Fi + 原生菜单 + 蓝牙固件 | **主体必须排在两个 PlugIn 前**；需 `mtkfe=native mtknativeif=1` |
| 17 | `BlueToolFixup.kext` | BrcmPatchRAM 蓝牙适配 | **必须排在下方 3 个 BT 补丁之前** |
| 18 | `LegionBtFix.kext` → `BtLeDlFix.kext` → `BtRpaFix.kext` | MT7925 蓝牙与连续互通 BLE/RPA 修复 | 解锁 AirDrop / Handoff / Apple Watch 解锁 |
| 19 | `ACPCapture.kext` | AMD ACP6x PDM 内置双麦驱动 | Game-5040 (MIT)，需配套 `mic/install.sh` 安装 HAL 插件 |
| 20 | `S5UsbKill.kext` | 修复插 USB 关机变重启 | Game-5040 (MIT)，IOKit PM 树钩子 |
| 21 | `ECFanPMIO.kext` | 8F06 EC 风扇 / 功耗墙 / CPPC 限频 | xiaoyizpast (MIT)，配套 Zfan 3.1.1 |
| (可选) | `HoRNDIS.kext` | Android USB 共享网络 | 默认 `Enabled: false` |

> 已移除 `SMCLightSensor.kext`（HP 8F06 无环境光传感器硬件，实测 0 实例）。

## 二、系统内用户态 / 独立驱动组件（不在 EFI 中）

| 组件 | 安装方式 | 说明 |
|---|---|---|
| **NullMoth NVIDIA 3.4.1** | [nullmoth/1401](https://github.com/nullmoth/1401) | RTX 5060/5070 Metal 4 加速、`NMXAudio`、可选 `nvmtl-boost` |
| **`ACPMicPlugin.driver`** | `sudo bash mic/install.sh` | CoreAudio HAL 内置双麦插件（含 Siri `'imic'`） |
| **Zfan 3.1.1** | Releases DMG 或 `sudo bash zfan/setup.sh` | 风扇 / CPPC / EC 功耗墙 / NVRM 实时 GPU 遥测 / GPU Boost 联动 |
| **240Hz HiDPI Display Override** | `sudo bash tools/display-hidpi/install.sh` | 解锁 `1440×900`..`2048×1280` @ 240Hz Retina 缩放 |
| **硬件背光重启记忆** | `sudo bash tools/brightness/install.sh` | LaunchDaemon 自动保存与恢复内屏亮度 |
| **连续互通相机垫片 (v1.1)** | `bash drivers/continuity-camera-caps/src/install.sh`（免 `sudo`） | 进程白名单版 `caps.dylib` + Metal 同步预热，解锁连续互通相机、人像/影室光特效与无线桌上视角 |
| **随航虚拟屏自愈守护** | `bash drivers/sidecar-fit-macos/src/install.sh`（免 `sudo`、免重启） | 无界面 AppKit `--watch` 守护，秒级修复随航 `2560×1440` 黑边及边栏/触控栏 `1x1 bounds` 永久模糊 |
| **随航硬件 NVENC 420 编码** | NullMoth 3.4.1 `NVMTL_NVENCVT=1` + `SidecarFix-NV`（`SIDECARFIX_MODE=420`，动态匹配 `*hevc*nvenc*`） | 替代高占用 x264 软编，实现 60 fps 硬件 HEVC 420（约 6 ms/帧、零掉帧） |
| **扬声器 10 段 EQ** | `sudo bash audio/install.sh` | BlackHole 2ch + CamillaDSP 10 段系统级均衡器 |
