[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Changelog

## Unreleased (2026-12-30) — RTX 5070 12 GB Static BAR1 Fix, Safe Caches & Antigravity Launcher (Issue #5)

- **Integrated @Game-5040's RTX 5070 Laptop 12 GB Slow VRAM Paging Fix** (closes [#5](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/5), upstream [`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752)):
  - Added [`tools/hidpi/test-bar1-16g.sh`](tools/hidpi/test-bar1-16g.sh) to opt-in 16 GB Static BAR1 (`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`) on 12 GB+ GPUs with dual backups, `plutil`/read-back validation, `bench`, and one-command `rollback` (cuts `3200×2000` Private Texture alloc/free from **`54.1 ms → 4.10 ms`**, **13.0× faster**; default EFI stays unchanged so RTX 5060 8 GB keeps its early boot progress bar).
  - Added [`tools/hidpi/tune-nvrm-conf.sh`](tools/hidpi/tune-nvrm-conf.sh) applying 4 verified safe surface-import caches while **locking `NVMTL_FC_SPEC=0`** (synced with @Game-5040's 2026-12-29 fix preventing macOS 26 transparent/blank app icons) and portable `--stock` rollback (`10.5 → 40.8 → 153.8 fps`, **-97.8%** VRAM allocations).
  - Added [`tools/hidpi/fix-nvmtl-icons.sh`](tools/hidpi/fix-nvmtl-icons.sh) (reboot-free macOS 26 blank icon recovery), [`tools/hidpi/antigravity-smooth.sh`](tools/hidpi/antigravity-smooth.sh) (ad-hoc signed launcher cutting Antigravity foreground VRAM allocations by **99% / 101×**), and [`tools/hidpi/probe-hidpi.sh`](tools/hidpi/probe-hidpi.sh) (5 s read-only quantitative WindowServer/NVAccel probe).
  - Added bilingual deep-dive guide [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](docs/RTX5070-12GB-BAR1-STATIC-FIX.md) and updated `docs/DISPLAY-SMOOTHNESS-240HZ.md`, `tools/hidpi/README.md`, `docs/README.md`, `tools/README.md`, `README.md`, `README.en.md`, `STATUS.md`, and `CREDITS.md`.

## v2.2.0 (2026-12-13) — Fixed `Macos setup tool` + Multi-OS Auto-Detection for OpenCore

- **Fixed ESP Upgrade Bug & Re-released `Macos setup tool.app` (v2.2.0)**:
  - Upgrading internal ESP now strictly preserves existing `Misc -> Entries`, `Misc -> BlessOverride`, real SMBIOS, AWDL-enabled `WTLWireless.kext` (`WTLWirelessAwdlIf`), and custom `UTBMap.kext`.
- **New Multi-OS Auto-Detector (`installer/macos/detect-os-entries.py`) & Dedicated GUI Tab**:
  - Derives byte-exact UEFI DevicePaths (`PciRoot/Pci/NVMe|Sata/HD(GPT)/...`) natively from macOS IORegistry.
  - Auto-detects **macOS**, **Windows** (prefers `bootmgfw-orig.efi` and rejects OpenCore shims to prevent boot menu loops), and **Linux** (Ubuntu, Fedora, Arch, Debian, Manjaro, openSUSE, Pop!_OS, NixOS, systemd-boot, rEFInd), merging deduplicated entries into OpenCore `Misc -> Entries`.
- **Self-Contained `Macos-setup-tool-2.2.0-macos.dmg`**: Bundles `Zfan 3.2.0`, zero-API-rate-limit `fetch-kexts.py`, user-scoped `continuity-camera-caps`/Dock fixes, `RecoveryKit`, and all bilingual pitfall guides.

## v2.1.1 (2026-12-12) — Zfan 3.2.0 Multi-GPU Auto-Detection (RTX 5060 / 5070 / 5070 Ti / 5080 / 5090)

- **Zfan 3.2.0 (`Zfan-3.2.0-macos.dmg`)**:
  - Automatic NVIDIA Blackwell Laptop GPU detection via live IORegistry PCI `device-id`, `subsystem-id`, `model`, `VRAM,totalMB`, and `nvrm-gpu-profile` — supports **RTX 5060 (`0x2D19`/`2D59`)**, **RTX 5070 (`0x2D18`/`2D58`)**, **RTX 5070 Ti (`0x2F18`/`2F58`)**, **RTX 5080 (`0x2C19`/`2C59`)**, and **RTX 5090 (`0x2C18`/`2C58`)** with real total VRAM (`8/12/16/24 GB`) and official TGP tier reporting.
  - Upgraded fan curve to **CPU + GPU dual-sensor control** with GPU-tier recommended curves for higher-TGP RTX 5070 Ti (140W) / RTX 5080 (175W) models, plus `GPUTemp.kext` IORegistry temperature fallback when EC `0xB7` reads `0`.
  - Added dedicated GPU Model & VRAM self-check item and dynamic UI labels.

## v2.1.0 (2026-12-12) — Native SwiftUI macOS GUI App & 9-Pitfall Windows Anti-Pitfall Suite

- **Native macOS SwiftUI GUI App (`installer/macos/Macos setup tool.app`)**: Built a standalone 4-tab SwiftUI graphical assistant with dedicated custom icon (Health & Pitfall Radar, One-Click Deploy & Modules, Rescue & Rollback Box, Built-in Anti-Pitfall Reference) backed by `SetupApp.swift` + `build-app.sh`.
- **Upgraded Windows 3-Tab Anti-Pitfall GUI (`installer/windows/OMEN-8F06-Wizard.ps1`)**:
  - Fixed Windows `BCD` lock backup failure (`bcdedit /export BCD.bak` + `robocopy /XF BCD`).
  - Added two-step removable USB hidden GPT ESP mounting (avoids Windows 11 VDS error) and auto-copied `RecoveryKit/` to visible USB data partitions.
  - Enhanced HP 8F06 mode with no-BOM `.contentVisibility = Disabled` to eliminate OpenCore menu loops, plus SHA-256 verified `NullMothSafe.efi` auto-inclusion.
  - Added **Tab 2: Dual-Boot & USB Toolbox** (one-click 8-hour UTC clock fix with China NTP, Fast Startup disable, hidden USB ESP mount/unmount, OpenCore/Panic log extractor) and **Tab 3: 9-Pitfall Checklist**.
- **Integrated Handover Recovery Kit & Bilingual Pitfall Docs**: Added `installer/recovery-kit/` (`finish-setup.sh`, `reset-to-setup.sh` v2 fixing macOS 26 `dscl -14120`, `WTLWireless/recovery-wifi.sh`), `tools/windows/{fix-windows-utc-time,revert-windows-local-time,toggle-usb-esp,grab-oc-logs}.ps1`, [`docs/INSTALL-PITFALLS-26.md`](docs/INSTALL-PITFALLS-26.md), [`docs/DUALBOOT-TIMEZONE.md`](docs/DUALBOOT-TIMEZONE.md), and [`docs/DISPLAY-SMOOTHNESS-240HZ.md`](docs/DISPLAY-SMOOTHNESS-240HZ.md).

## v2.0.0 (2026-12-12) — Unified Co-Maintained Release · Turnkey GUI Installers · Zfan 3.1.1

### 1. Official Repository Merger & Co-Maintenance
- Merged **[Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)** (MIT) preserving full Git history (`git merge --allow-unrelated-histories`); now co-maintained by **@xiaoyizpast** and **@Game-5040**, covering both **RTX 5060** and **RTX 5070** HP OMEN 16 (8F06) models.
- Integrated Game-5040's complete 22-section guide ([`docs/INSTALL-GUIDE-8F06.md`](docs/INSTALL-GUIDE-8F06.md)), 8 deep-dive technical docs (`docs/`), `snippets/`, and 9 utilities (`tools/`, with hardcoded user paths sanitized).
- Integrated three standalone Game-5040 MIT driver repos into `drivers/`: `s5usbkill-macos` (USB shutdown fix), `gputemp-macos` (Blackwell GPU temp SMC `TG0D/TG0P`), and `continuity-camera-caps` (Continuity Camera effects & wireless Desk View).
- Added dedicated attribution matrix **[CREDITS.md](CREDITS.md)** and upgraded all documentation across the repository to **English-first bilingual** format.

### 2. Built-from-Scratch Turnkey GUI Installers (Legacy Scripts Deprecated)
- Unified single-source manifest [`tools/kexts.json`](tools/kexts.json) (Schema v2) & cross-platform fetcher [`fetch-kexts.py`](fetch-kexts.py) (`github_release` / `direct_url` / `github_repo_zip` / `local`, `--profile minimal|full`, `--mirror`).
- **Windows GUI Wizard ([`installer/windows/`](installer/windows/))**: Double-click `安装与制作EFI（双击运行）.bat` for a native WinForms wizard (zero CLI, zero Python) with 8F06/USB auto-detection, smart mirror fallback, automatic random SMBIOS generation, non-destructive ESP writer (preserves `\EFI\Microsoft`), and HP `bootmgfw` safe shim mode.
- **macOS GUI Assistant ([`installer/macos/`](installer/macos/))**: Double-click `一键部署与系统完善（双击运行）.command` for automatic health checks, One-Click Full Setup (inherits existing real SMBIOS), Custom Multi-Select, One-Click Troubleshooting, and One-Click Desktop Backup Rollback.
- Officially marked legacy `tools/windows/get-efi.ps1` and `tools/macos/get-efi.sh` as **Deprecated**.
- Upgraded `boards/8F06/EFI/OC/config.plist` to verified macOS 26.7.3 baseline (`WTLWireless 0.15.5`, Continuity BT stack, `S5UsbKill`, `GPUTemp`, `ACPCapture`, `ECFanPMIO`, real CPU name, fixed 240Hz without `nvfbvrr=1`, removed unused `SMCLightSensor`).

### 3. Zfan 3.1.1 & 240Hz Retina HiDPI
- **Zfan 3.1.1 (`Zfan-3.1.1-macos.dmg`)**: Added `NVRMTelemetry.swift` rootless RTX 50 core/memory clocks & P-State, real battery total system power (`V × |A|`), 2×2 high-density telemetry + 6 sparklines, and fixed background idle CPU from ~21% down to **0.0%**.
- Added **[`tools/display-hidpi/`](tools/display-hidpi/)**: Auto-detects panel EDID to generate Apple Retina Display Override (`1440×900`..`2048×1280` @ 240Hz) with Dock/flicker tuning.

## v1.4.1 (2026-12-11)
- **Zfan 3.0.1**: Added NullMoth `nvmtl-boost` quick toggle & AC/battery auto-switching.

## v1.4.0 (2026-12-10)
- **Zfan 3.0.0**: Complete G-Helper-style SwiftUI redesign, custom app icon, CPU-temp-only default status bar, self-check drawer, logging, and DMG packaging.

## v1.3.0 (2026-12-09)
- Integrated `Game-5040/acp6x-pdm-macos` (MIT) built-in mic driver; updated prebuilt `ECFanPMIO.kext 0.2` verifying CPPC & EC power limits.

---

<a id="简体中文"></a>

# 更新日志（CHANGELOG）

## 未发布（2026-12-30）— 整合 RTX 5070 12 GB 显存分页慢根治方案、安全缓存与 Antigravity 启动器（Issue #5）

- **整合 @Game-5040 提交的 RTX 5070 Laptop 12 GB 显存分页慢根治方案**（关联 [#5](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/5)，上游 [`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752)）：
  - 新增 [`tools/hidpi/test-bar1-16g.sh`](tools/hidpi/test-bar1-16g.sh)：为 12 GB+ 显卡按需启用 16 GB Static BAR1（`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`），自带双备份、`plutil`/读回校验、`bench` 基准核验与一键回滚（`3200×2000` 纹理分配/释放耗时 **`54.1 ms → 4.10 ms`**，提速 **13.0×**；默认 EFI 模板保持原样以确保 RTX 5060 8 GB 开机进度条不受影响）。
  - 新增 [`tools/hidpi/tune-nvrm-conf.sh`](tools/hidpi/tune-nvrm-conf.sh)：写入 4 项已验证零花屏表面导入缓存，并同步 @Game-5040 2026-12-29 修正**永久锁定 `NVMTL_FC_SPEC=0`**（避免 macOS 26 图标透明空白 Bug），同时通用化 `--stock` 原厂回滚逻辑（HiDPI 帧率 **`10.5 → 40.8 → 153.8 fps`**，显存分配 **-97.8%**）。
  - 新增 [`tools/hidpi/fix-nvmtl-icons.sh`](tools/hidpi/fix-nvmtl-icons.sh)（免重启修复 macOS 26 空白图标）、[`tools/hidpi/antigravity-smooth.sh`](tools/hidpi/antigravity-smooth.sh)（自签启动器将 Antigravity 前台显存风暴直降 **99% / 101×**，不动本体签名）与 [`tools/hidpi/probe-hidpi.sh`](tools/hidpi/probe-hidpi.sh)（5 秒只读定量采样探针）。
  - 新增双语专题文档 [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)，同步更新 `docs/DISPLAY-SMOOTHNESS-240HZ.md`、`tools/hidpi/README.md`、`docs/README.md`、`tools/README.md`、`README.md`、`README.en.md`、`STATUS.md` 与 `CREDITS.md`。

## v2.2.0（2026-12-13）— 修复 `Macos setup tool` 并新增全盘多操作系统检测写入 OpenCore

- **彻底修复升级 ESP 丢失 Windows 启动项与覆盖 AWDL 网卡的 bug，重新发布 `Macos setup tool.app`（v2.2.0）**：
  - 升级内置 ESP 前强制保留原有 `Misc -> Entries`、`Misc -> BlessOverride`、真实 SMBIOS、已安装的 AWDL 版 `WTLWireless.kext`（含 `WTLWirelessAwdlIf`）与用户自定义 `UTBMap.kext`。
- **全新全盘多系统 UEFI 自动检测引擎（`installer/macos/detect-os-entries.py`）与独立图形标签页**：
  - 直接通过 macOS IORegistry 精确推导 NVMe/SATA + GPT 分区的标准 UEFI DevicePath（`PciRoot/Pci/NVMe|Sata/HD(GPT)/...`）。
  - 自动检测 **macOS**、**Windows**（优先 `bootmgfw-orig.efi`，校验排除 OpenCore 占位防套娃）与 **Ubuntu / Fedora / Arch / Debian / Manjaro / openSUSE / Pop!_OS / NixOS / systemd-boot / rEFInd**，自动去重写入 OpenCore `Misc -> Entries` 并配置 `.contentVisibility = Disabled` 防重复。
- **自包含安装包 `Macos-setup-tool-2.2.0-macos.dmg`**：内置 `Zfan 3.2.0`、零 API 403 限流驱动拉取、`$SUDO_USER` 权限隔离、`RecoveryKit` 与全部双语文档。

## v2.1.1（2026-12-12）— Zfan 3.2.0 全系 RTX 50 GPU 自动识别与多机型适配

- **Zfan 3.2.0（`Zfan-3.2.0-macos.dmg`）**：
  - 新增 IORegistry PCI `device-id` / `subsystem-id` / `model` / `VRAM,totalMB` / `nvrm-gpu-profile` 自动硬件探测，无需手动切换即可完整适配 **RTX 5060（`2D19`/`2D59`）**、**RTX 5070（`2D18`/`2D58`）**、**RTX 5070 Ti（`2F18`/`2F58`）**、**RTX 5080（`2C19`/`2C59`）** 与 **RTX 5090（`2C18`/`2C58`）**，实时显示真实显存总量（`8/12/16/24 GB`）与官方 TGP 档位。
  - 温控曲线升级为 **CPU + GPU 双传感器联合驱动**，针对高 TGP 的 5070 Ti（140W）/ 5080（175W）内置更积极的推荐默认曲线与 GPU 温度偏置；当 EC `0xB7` 返回 `0` 时自动回退读取 `GPUTemp.kext` 传感器。
  - 环境自检新增「GPU 型号与显存自动识别」专项，并移除界面中所有写死的 RTX 5060 / 8192MB / 8F06 字段。

## v2.1.0（2026-12-12）— 原生 macOS SwiftUI 图形助手 · Windows 三标签页 9 大避坑向导

- **全新原生 macOS SwiftUI 图形应用（`installer/macos/Macos setup tool.app`）**：配备专属全新图标，四页原生图形界面（14 项体检与防闪烁雷达、一键部署与满血完善、急救与桌面备份回滚箱、内置避坑百科），免 Xcode 直接双击运行。
- **全面升级 Windows 三标签页防踩坑图形向导（`installer/windows/OMEN-8F06-Wizard.ps1`）**：
  - 修复 Windows 独占锁定 `BCD` 导致的备份失败（改用 `bcdedit /export` + `robocopy /XF BCD`）；
  - U 盘模式采用两步法安全挂载隐藏 GPT ESP（避开 Win11 VDS 报错），并同步复制 `RecoveryKit/` 到可见数据分区；
  - HP 8F06 兼容模式自动写无 BOM `.contentVisibility = Disabled` 消除选单套娃，并自动校验拉取 `NullMothSafe.efi`；
  - 新增 **工具箱标签页**（一键修复双系统 8 小时时间差 + 国内 NTP、关闭快速启动、挂载/卸载隐藏 U 盘 ESP、提取 OpenCore/Panic 日志）与 **9 大避坑速查页**。
- **收入交接包急救套件与双语避坑文档**：新增 `installer/recovery-kit/`（`finish-setup.sh`、修复 `dscl -14120` 的 `reset-to-setup.sh` v2、`WTLWireless/recovery-wifi.sh`）、`tools/windows/` 双系统与 U 盘脚本、[`docs/INSTALL-PITFALLS-26.md`](docs/INSTALL-PITFALLS-26.md)、[`docs/DUALBOOT-TIMEZONE.md`](docs/DUALBOOT-TIMEZONE.md) 与 [`docs/DISPLAY-SMOOTHNESS-240HZ.md`](docs/DISPLAY-SMOOTHNESS-240HZ.md)。

## v2.0.0（2026-12-12）— 仓库正式合并 · 双击懒人图形向导 · Zfan 3.1.1 · 全仓英前双语

### 1. 仓库正式合并与共同维护
- 以保留完整 Git 历史方式（`git merge --allow-unrelated-histories`）正式合并 **[Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)**（MIT），项目由 **@xiaoyizpast** 与 **@Game-5040** 共同维护，完整覆盖 **RTX 5060** 与 **RTX 5070** 两款 HP OMEN 16 (8F06) 机型。
- 合入 Game-5040 完整 22 节实战指南（[`docs/INSTALL-GUIDE-8F06.md`](docs/INSTALL-GUIDE-8F06.md)）、8 篇深度攻关文档（`docs/`）、`snippets/` 与 9 套实用排障工具（`tools/`，已统一清理原硬编码路径）。
- 同步收入 Game-5040 三个独立 MIT 子仓源码至 `drivers/`：`s5usbkill-macos`、`gputemp-macos`、`continuity-camera-caps`。
- 新增独立归属总表 **[CREDITS.md](CREDITS.md)**，并将仓库全部文档统一升级为 **英语前置 + 中文完整对照** 双语格式。

### 2. 完全从零重构 Windows & macOS 懒人双击图形向导（旧版标记已弃用）
- 新增统一驱动源清单 [`tools/kexts.json`](tools/kexts.json)（Schema v2）与跨平台拉取引擎 [`fetch-kexts.py`](fetch-kexts.py)。
- 全新从零打造 **[`installer/windows/`](installer/windows/)**（双击 `安装与制作EFI（双击运行）.bat` 启动原生 WinForms 图形向导）与 **[`installer/macos/`](installer/macos/)**（双击 `一键部署与系统完善（双击运行）.command` 启动原生图形完善向导）。
- 旧版 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 正式标记 **已弃用（Deprecated）**。
- 升级 `boards/8F06/EFI/OC/config.plist` 至 26.7.3 黄金基线。

### 3. Zfan 3.1.1 与 240Hz HiDPI 调优
- **Zfan 3.1.1**（`Zfan-3.1.1-macos.dmg`）：新增 `NVRMTelemetry.swift` 免 root 实时读取 RTX 50 核心/显存频率与 P-State、电池模式精确整机功耗、后台空闲 CPU 降至 **0.0%**。
- 新增 **[`tools/display-hidpi/`](tools/display-hidpi/)**：解锁 `1440×900`..`2048×1280` @ 240Hz Retina 缩放并根治掉帧与闪烁。

## v1.4.1（2026-12-11）
- **Zfan 3.0.1**：新增 NullMoth GPU 满频（`nvmtl-boost`）一键切换与插拔电自动联动。

## v1.4.0（2026-12-10）
- **Zfan 3.0.0**：G-Helper 风格全面重构、定制图标、环境自检、日志输出与 DMG 打包。

## v1.3.0（2026-12-09）
- 整合 `Game-5040/acp6x-pdm-macos`（MIT）解决内置双麦与 Siri；更新 `ECFanPMIO.kext 0.2`。
