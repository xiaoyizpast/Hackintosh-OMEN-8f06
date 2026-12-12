[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Changelog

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
