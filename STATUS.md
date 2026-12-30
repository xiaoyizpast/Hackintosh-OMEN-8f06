[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# HP OMEN 16 (8F06) Current Status & Roadmap (v2.0.0)

- **Verified OS**: macOS **26.7.3 Tahoe (`25G342`)** / Darwin `25.6.0`
- **Bootloader**: OpenCore **1.0.9**
- **GPU Driver**: NullMoth NVIDIA **3.4.1** (Metal 4)
- **Verified GPUs**: RTX 5060 Laptop (`@xiaoyizpast`) & RTX 5070 Laptop (`@Game-5040`)

## Verified & Working on Both Machines

- [x] **Boot & Multi-boot**: OpenCore 1.0.9, Windows dual-boot (incl. HP 8F06 `bootmgfw` safe shim), Ubuntu triple-boot (`OpenLinuxBoot` + `Ext4Dxe`)
- [x] **Display & 240Hz HiDPI**: NullMoth 3.4.1 Metal 4 + built-in `2560×1600@240Hz` + Apple Retina HiDPI (`1440×900`..`2048×1280` @ 240Hz) + Dock/Stage Manager/Electron flicker fixes
- [x] **RTX 5070 12 GB Slow VRAM Paging Fix**: 16 GB Static BAR1 (`tools/hidpi/test-bar1-16g.sh`, **13.0× faster VA ops**: `54.1 ms → 4.10 ms`) + safe surface-import caches (`tools/hidpi/tune-nvrm-conf.sh`, `NVMTL_FC_SPEC=0` locked, **`10.5 → 153.8 fps`**) + macOS 26 blank icon fixer (`fix-nvmtl-icons.sh`) + Antigravity anti-VRAM-storm launcher (**-99% VRAM allocs**); see [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)
- [x] **Hardware Backlight & Persistence**: `nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon
- [x] **Networking & Full Continuity Suite**: `WTLWireless 0.15.5` + clean upstream AWDL (PR #17 `awdl-full-test`, without local 31/32 hack) + `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + `continuity-camera-caps` (v1.1 process-allowlisted) + `sidecar-fit-macos`
  - Bidirectional AirDrop (30–45 MB/s; `MtkAwdlSync` 99.23%), Universal Control, Apple Watch Unlock, Wired/Wireless Sidecar (**60 fps** hardware NVENC HEVC 420 via NullMoth 3.4.1 `NVMTL_NVENCVT=1` + `SidecarFix-NV`, `Enc_time 5.9–7.9 ms`, `drop_fps=0`; `sidecar-fit-macos` fixes `2560×1440` letterboxing & Sidebar/Touch Bar `1x1 bounds` blur lock), Continuity Camera effects & Wireless Desk View, iPhone 5 GHz hotspot
- [x] **Built-in Dual Mic & Siri**: `ACPCapture.kext` + `ACPMicPlugin.driver` (`@Game-5040/acp6x-pdm-macos`)
- [x] **Speaker Output & System EQ**: `NMXAudio` + optional BlackHole 2ch + CamillaDSP 10-band EQ
- [x] **Thermal, Frequency Cap, Power Limit & Telemetry**: **Zfan 3.2.0** + `ECFanPMIO.kext` (auto-detects RTX 5060–5090, CPPC `MSR 0xC00102B3`, EC `0x37/0x38`, rootless NVRM RTX 50 clocks/P-State, battery total power, `nvmtl-boost` auto-switch, 0.0% idle CPU)
- [x] **GPU Temp SMC**: `GPUTemp.kext` (Blackwell THERM → `TG0D`/`TG0P`)
- [x] **Shutdown with USB Attached**: `S5UsbKill.kext` (IOKit PM tree `systemWillShutdown` hook)
- [x] **Battery & AC Adapter Status**: `ECEnabler` + `SMCBatteryManager` + `SSDT-AC.aml`
- [x] **146 Hz Zero-Drop Trackpad Upgrade**: Optional [`voodooi2chid-amd-gpiopoll`](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll) (`vi2cgp=1`) — AMD GPIO pin 8 level-gated polling + hardware `Scan Time` timestamps (**95.3→146.3 Hz**, **51.4%→0% drops**, **17.6× less jitter**, zero IRQ 7 storm risk; see [`docs/TOUCHPAD-146HZ-GPIOPOLL.md`](docs/TOUCHPAD-146HZ-GPIOPOLL.md))
- [x] **Real CPU Name**: About This Mac displays `AMD Ryzen 9 9955HX`
- [x] **Turnkey GUI Installers**: Rebuilt `installer/windows/安装与制作EFI（双击运行）.bat` & `installer/macos/Macos setup tool.app` (v2.2.0) + single manifest `tools/kexts.json` (legacy `tools/*/get-efi.*` deprecated)

## Roadmap

- [ ] Harden `ECFanPMIO.kext` with 30s heartbeat watchdog, `systemWillShutdown` auto-fan/CPPC reset, and `ec_read_stable` temperature filtering (per `docs/Zfan复用评估.md`)
- [ ] Track upstream `WTLWireless` PR #17 merge into mainline releases for out-of-the-box AWDL binaries
- [ ] Track upstream NullMoth support for auto-growing BAR1 to 16 GB on 12 GB+ GPUs (`nullmoth/nvidia-macos-driver#752`), H.264 HW decode, and default glass icon rendering fixes

## Hardware / Architectural Limitations

- **S3 Sleep**: HP 8F06 firmware only declares Modern Standby (S0ix); no hardware S3.
- **AMD 9955HX iGPU / Hybrid Output**: No production RDNA2 iGPU driver on macOS; keep BIOS MUX set to Discrete.
- **Standalone GPU Wattage & AC Wall Total Power**: NullMoth 3.4.1 does not compile `PMGR_PWR_MONITOR_GET_STATUS` (`0x20802607`), and board 8F06 EC lacks an AC wall-input current sensor (battery mode provides accurate `V × |A|` total system power).

---

<a id="简体中文"></a>

# HP OMEN 16 (8F06) 当前进展与路线图（v2.0.0）

- **最新验证系统**：macOS **26.7.3 Tahoe（25G342）** / Darwin 25.6.0
- **引导器**：OpenCore **1.0.9**
- **显卡驱动**：NullMoth NVIDIA **3.4.1**（Metal 4）
- **实测覆盖显卡**：RTX 5060 Laptop（`@xiaoyizpast`）与 RTX 5070 Laptop（`@Game-5040`）

## 已完成并双机验证

- [x] **引导与多系统**：OpenCore 1.0.9、Windows 双系统（含 HP 8F06 `bootmgfw` 安全占位）、Ubuntu 三系统（`OpenLinuxBoot` + `Ext4Dxe`）
- [x] **显示与高刷**：NullMoth 3.4.1 Metal 4 + 内屏 2560×1600@240Hz 真高刷 + Apple Retina HiDPI（`1440×900`..`2048×1280`@240Hz）+ 消除 Dock/台前调度掉帧与 Electron 闪烁
- [x] **RTX 5070 12 GB 显存分页慢根治**：16 GB Static BAR1（`tools/hidpi/test-bar1-16g.sh`，**页表提速 13.0×**：`54.1 ms → 4.10 ms`）+ 安全表面导入缓存（`tools/hidpi/tune-nvrm-conf.sh`，已锁定 `NVMTL_FC_SPEC=0`，**`10.5 → 153.8 fps`**）+ macOS 26 空白图标免重启修复（`fix-nvmtl-icons.sh`）+ Antigravity 防显存风暴启动器（**前台显存分配 -99%**）；详见 [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)
- [x] **硬件背光 + 重启记忆**：`nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon
- [x] **网络与连续互通全家桶**：`WTLWireless 0.15.5` + 纯净上游 AWDL（PR #17 `awdl-full-test`，已移除本地 31/32 补丁）+ `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + `continuity-camera-caps`（v1.1 进程白名单）+ `sidecar-fit-macos`
  - AirDrop 双向（30–45 MB/s，`MtkAwdlSync` 99.23%）、通用控制、Apple Watch 解锁、有线/无线 Sidecar（NullMoth 3.4.1 `NVMTL_NVENCVT=1` + 升级版 `SidecarFix-NV` 硬件 NVENC HEVC 420 满帧 **60 fps**、`Enc_time 5.9–7.9 ms`、`drop_fps=0`；`sidecar-fit-macos` 自动修复 `2560×1440` 黑边与边栏/触控栏 `1x1 bounds` 永久模糊）、连续互通相机特效与无线桌上视角、iPhone 5 GHz 热点
- [x] **内置双麦与 Siri**：`ACPCapture.kext` + `ACPMicPlugin.driver`（`@Game-5040/acp6x-pdm-macos`）
- [x] **扬声器输出与系统级 EQ**：`NMXAudio` + 可选 BlackHole 2ch + CamillaDSP 10 段均衡器
- [x] **散热、频率上限、功耗墙与实时遥测**：**Zfan 3.2.0** + `ECFanPMIO.kext`（自动识别 RTX 5060–5090、CPPC `MSR 0xC00102B3`、EC `0x37/0x38`、NVRM 免 root GPU 频率/P-State、电池整机功耗、`nvmtl-boost` 自动联动、0.0% 后台空闲 CPU）
- [x] **GPU 温度 SMC**：`GPUTemp.kext`（Blackwell THERM → `TG0D`/`TG0P`）
- [x] **接 USB 关机断电**：`S5UsbKill.kext`（IOKit PM 树 `systemWillShutdown` 钩子）
- [x] **电池与 AC 状态**：`ECEnabler` + `SMCBatteryManager` + `SSDT-AC.aml`
- [x] **触控板 146 Hz 零丢帧升级**：可选 [`voodooi2chid-amd-gpiopoll`](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)（`vi2cgp=1`）——AMD GPIO pin 8 电平门控轮询 + 硬件 `Scan Time` 时间戳（**95.3→146.3 Hz**、**丢帧 51.4%→0%**、**主机抖动降 17.6×**、零 IRQ 7 中断风险；见 [`docs/TOUCHPAD-146HZ-GPIOPOLL.md`](docs/TOUCHPAD-146HZ-GPIOPOLL.md)）
- [x] **真实 CPU 名称**：关于本机显示 `AMD Ryzen 9 9955HX`
- [x] **双端重构懒人图形向导**：全新 `installer/windows/安装与制作EFI（双击运行）.bat`（原生 WinForms GUI）、`installer/macos/Macos setup tool.app`（v2.2.0 原生 SwiftUI 图形助手）与单一清单 `tools/kexts.json`（旧版 `tools/*/get-efi.*` 已正式弃用）

## 后续优化方向

- [ ] `ECFanPMIO.kext` 增强：引入 30 秒心跳看门狗、`systemWillShutdown` 自动归还 EC 风扇与 CPPC 复位、`ec_read_stable` 脏读过滤（采纳 `docs/Zfan复用评估.md` 审计建议）
- [ ] 跟进上游 `WTLWireless` PR #17 正式合入主线，使 `fetch-kexts.py` 无需手动编译即可直接获得完整 AWDL 二进制
- [ ] 跟进 NullMoth 后续版本对 12 GB+ 显卡自动放大 16 GB BAR1（`nullmoth/nvidia-macos-driver#752`）、H.264 硬解与系统默认玻璃图标渲染残影的修复

## 硬件或架构级不可解项

- **S3 睡眠**：HP 8F06 主板固件仅声明 Modern Standby (S0ix)，无硬件 S3 状态。
- **AMD 9955HX 核显 / 混合显卡输出**：macOS 无正式 RDNA2 核显完整驱动，BIOS 请保持独显直连（Discrete）。
- **独立 GPU 实时瓦数与插电整机功耗**：NullMoth 3.4.1 未编译 `PMGR_PWR_MONITOR_GET_STATUS` (`0x20802607`)，8F06 EC 无独立插电整机电流传感器（电池模式已有真实 `V × |A|` 整机功耗）。
