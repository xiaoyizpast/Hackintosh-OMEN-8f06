[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Turnkey Anti-Pitfall GUI Installers (Windows & macOS · v2.1.0)

> **Native graphical applications built from scratch for both Windows and macOS** — encoding every real-world installation, Recovery, dual-boot clock, HP firmware, and 240Hz display pitfall fix directly into point-and-click wizards. Legacy scripts (`tools/windows/get-efi.ps1` and `tools/macos/get-efi.sh`) are officially **Deprecated**.

## 1. Windows — Native 3-Tab WinForms Anti-Pitfall Wizard (`installer/windows/`)

Extract the repository and double-click:
👉 **[`installer/windows/安装与制作EFI（双击运行）.bat`](windows/安装与制作EFI（双击运行）.bat)** (Zero CLI, zero Python)

- **Tab 1 — One-Click EFI Builder & Safe Deployer**:
  - Auto-detects HP `8F06` board, CPU, GPU, USB disks, and Windows UTC clock status.
  - Auto-fetches & SHA-256 verifies **`NullMothSafe.efi`** into `EFI/OC/Tools/` and bundles **`RecoveryKit/`** (offline Wi-Fi + black-screen setup bypass) alongside Desktop/USB outputs.
  - **USB Mode**: Uses safe two-step GPT ESP mounting (`Basic Data → write + Write-VolumeCache → restore UEFI ESP`), avoiding Windows 11 VDS errors and syncing `RecoveryKit/` to the visible data partition so macOS Recovery can mount it.
  - **Internal ESP / HP 8F06 Mode**: Backs up via `bcdedit /export BCD.bak` + `robocopy /XF BCD` (avoids Windows BCD lock failure), preserves `\EFI\Microsoft`, and writes no-BOM `.contentVisibility = Disabled` to eliminate OpenCore menu loops.
- **Tab 2 — Dual-Boot & USB Anti-Pitfall Toolbox**:
  - One-click **Fix 8-Hour Dual-Boot Clock Drift** (`RealTimeIsUniversal = 1` + `ntp.aliyun.com` / `ntp.tencent.com`) + one-click revert.
  - One-click **Disable Windows Fast Startup** (`HiberbootEnabled = 0`).
  - One-click **Mount / Unmount Hidden USB GPT ESP** & **Grab OpenCore / Panic Logs to Desktop**.
- **Tab 3 — Built-in 9-Pitfall Pre-Flight Checklist**.

## 2. macOS — Native SwiftUI GUI App (`Macos setup tool.app`)

Double-click directly in Finder (no Xcode or Command Line Tools required):
- 👉 **`installer/macos/Macos setup tool.app`** (or double-click **`installer/macos/一键部署与系统完善（双击运行）.command`**)
- Source code: [`installer/macos/app/SetupApp.swift`](macos/app/SetupApp.swift) · Rebuild script: `bash installer/macos/build-app.sh`

**4-Tab Native SwiftUI Interface**:
1. **Health & Anti-Pitfall Radar**: Scans 14 real-time items (NullMoth NVRM, `nvrm610.conf` flicker flags, `nvfbvrr=1`, Dock magnification, Wi-Fi, Continuity BT stack, AirDrop `awdl0`, Dual Mic, `S5UsbKill`, `GPUTemp`, Zfan 3.1.1, 240Hz HiDPI, Backlight persistence, Continuity Camera caps) + one-click flicker/stutter cleaner.
2. **One-Click EFI Upgrade & Full Setup**: Checkboxes for ESP upgrade (auto-backups, inherits real SMBIOS, preserves Windows/Ubuntu, includes `NullMothSafe.efi`), Mic, Zfan 3.1.1, 240Hz HiDPI, Backlight persistence, Continuity Camera caps, optional 10-band EQ, and pitfall cleanup — single native macOS admin authorization dialog with live log output.
3. **Rescue & Rollback Box**: Zero-risk Desktop export (`EFI` + `RecoveryKit`), one-click ESP rollback from `Desktop/EFI-backup-*.zip`, `-v` verbose boot toggle, and direct links to pitfall docs.
4. **Built-in Anti-Pitfall Encyclopedia**: Quick reference for black-screen Setup Assistant (`finish-setup.sh` → NullMoth → `reset-to-setup.sh` v2), Recovery Wi-Fi, 2-minute first GPU boot pause, 240Hz stutter, and dual-boot clock fixes.

## 3. macOS 26 Recovery Rescue Kit (`installer/recovery-kit/`)

See [`installer/recovery-kit/README.md`](recovery-kit/README.md) — contains `WTLWireless/recovery-wifi.sh` (`mtkwifi 0.15.5`), `finish-setup.sh`, and `reset-to-setup.sh` (v2, fixing macOS 26 `dscl -delete` `-14120`).

---

<a id="简体中文"></a>

# 防踩坑图形化一键安装与完善套件（Windows & macOS · v2.1.0）

> **Windows 与 macOS 双端均为真正独立的原生图形界面应用**，把 9 大装机踩坑与 5 大 240Hz 掉帧/闪烁雷区的实测解法全部做成点选式防护。旧版 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 已正式标记 **已弃用（Deprecated）**。

## 一、Windows 端：原生三标签页 WinForms 防踩坑向导（`installer/windows/`）

下载解压本仓库后，直接双击运行：
👉 **[`installer/windows/安装与制作EFI（双击运行）.bat`](windows/安装与制作EFI（双击运行）.bat)**（零命令行、零 Python）

- **标签页 1 — 🚀 一键制作与部署 EFI**：
  - 自动体检 HP 8F06 主板、CPU、GPU、U 盘列表及 Windows 双系统时钟状态。
  - 自动拉取并校验 **`NullMothSafe.efi`**（SHA-256）放入 `EFI/OC/Tools/`，导出桌面或写 U 盘时自动附带 **`RecoveryKit/`** 急救包（Recovery 命令行连 Wi-Fi + 绕过黑屏设置向导）。
  - **U 盘写入模式**：内置两步法安全挂载隐藏 GPT ESP（彻底避开 Win11 VDS 报错），同时把 `RecoveryKit/` 同步拷入 U 盘可见数据分区，确保进 Recovery 能直接挂载使用。
  - **本机 ESP / HP 8F06 兼容模式**：先 `bcdedit /export BCD.bak` 再 `robocopy /XF BCD`（彻底避开 Windows 锁死 BCD 导致备份失败），绝不删除 `\EFI\Microsoft`，并自动写入无 BOM `.contentVisibility = Disabled` 消除 OpenCore 选单套娃。
- **标签页 2 — 🛠️ 双系统与 U 盘避坑工具箱**：
  - 一键修复 **Windows + macOS 双系统 8 小时时间差**（写 `RealTimeIsUniversal = 1` + 切换 `ntp.aliyun.com` / `ntp.tencent.com` 强制对时）+ 一键回滚。
  - 一键关闭 Windows **快速启动**（`HiberbootEnabled = 0`）。
  - 一键安全 **挂载 / 卸载 U 盘隐藏 GPT ESP** 与 **提取 OpenCore / Panic 排障日志至桌面**。
- **标签页 3 — 📖 装机 9 大避坑速查清单**。

## 二、macOS 端：原生 SwiftUI 图形界面 App（`Macos setup tool.app`）

在访达（Finder）中直接双击打开（免 Xcode、免装 Command Line Tools）：
- 👉 **`installer/macos/Macos setup tool.app`**（或双击 **`installer/macos/一键部署与系统完善（双击运行）.command`**）
- 源码位于 [`installer/macos/app/SetupApp.swift`](macos/app/SetupApp.swift)，可随时运行 `bash installer/macos/build-app.sh` 重新编译。

**四页现代原生 SwiftUI 窗口**：
1. **🩺 体检与防踩坑雷达**：实时扫描 14 项核心与高危雷区（NullMoth 驱动、`nvrm610.conf` 实验闪烁参数、`nvfbvrr=1`、Dock 放大掉帧、Wi-Fi、连续互通蓝牙、AirDrop `awdl0`、内置双麦、`S5UsbKill`、`GPUTemp`、Zfan 3.1.1、240Hz HiDPI、亮度记忆、相机特效），支持一键清理闪烁与掉帧雷区。
2. **🚀 一键部署完善**：复选框按需勾选升级本机 ESP（自动备份 + 无缝继承真实 SMBIOS + 保留多系统 + 含 `NullMothSafe.efi`）与全套模块，原生系统密码弹窗一次授权，底部实时输出日志。
3. **🛡️ 急救与回滚箱**：一键导出桌面 `EFI + RecoveryKit`、下拉选择桌面 `EFI-backup-*.zip` 一键无损还原 ESP、一键切换 `-v` 启动跑码。
4. **📖 避坑速查百科**：内置黑屏设置向导两段法、Recovery 联网、首次加载停顿 2 分钟、240Hz 防闪烁与双系统时间差完整速查卡。

## 三、macOS 26 Recovery 急救包（`installer/recovery-kit/`）

详见 [`installer/recovery-kit/README.md`](recovery-kit/README.md)，内置 `WTLWireless/recovery-wifi.sh`（`mtkwifi 0.15.5`）、`finish-setup.sh` 及修复了 macOS 26 `dscl -14120` 权限错的 `reset-to-setup.sh`（v2）。
