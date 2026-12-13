[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Turnkey Anti-Pitfall GUI Installers (Windows & macOS · v2.2.0)

> **Native graphical applications built from scratch for both Windows and macOS** — encoding real-world installation, Multi-OS OpenCore detection, Recovery, dual-boot clock, HP firmware, and 240Hz display pitfall fixes directly into point-and-click apps. Legacy scripts (`tools/windows/get-efi.ps1` and `tools/macos/get-efi.sh`) remain **Deprecated**.

## 1. macOS — Native SwiftUI App (`Macos setup tool.app` · v2.2.0)

Download **`Macos-setup-tool-2.2.0-macos.dmg`** from [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases) (drag into `Applications`, fully self-contained) or double-click **`installer/macos/Macos setup tool.app`** inside this repository.

**What's Fixed & Upgraded in v2.2.0**:
- **Multi-OS Auto-Detection & OpenCore Boot Entries** ([`detect-os-entries.py`](macos/detect-os-entries.py)):
  - Automatically derives byte-exact UEFI DevicePaths (`PciRoot/Pci/NVMe|Sata/HD(GPT)/...`) directly from macOS IORegistry.
  - Scans all physical disks for **macOS**, **Windows** (prefers `bootmgfw-orig.efi`, verifies non-OpenCore `bootmgfw.efi` to prevent menu loops), and **Linux** (Ubuntu, Fedora, Arch, Debian, Manjaro, openSUSE, Pop!_OS, NixOS, systemd-boot, rEFInd).
  - Deduplicates and writes them into OpenCore `Misc -> Entries`, while **always preserving 100% of existing custom `Misc -> Entries`**, real SMBIOS, AWDL `WTLWireless.kext` (`WTLWirelessAwdlIf`), and custom `UTBMap.kext`.
- **Zero GitHub API 403 Rate Limits**: Uses web redirect + pinned fallback URLs (`fetch-kexts.py`).
- **User-Scoped Permissions**: `continuity-camera-caps` and Dock preferences properly apply to the logged-in user (`$SUDO_USER`).
- **5-Tab Native SwiftUI UI**: Health & Pitfall Radar, **Multi-OS Boot Manager**, One-Click Deploy & Full Setup (bundles `Zfan 3.2.0` & `NullMothSafe.efi`), Rescue & Rollback Box, and Pitfall Encyclopedia.

## 2. Windows — Native 3-Tab WinForms Anti-Pitfall Wizard (`installer/windows/`)

Extract the repository and double-click **`installer\windows\安装与制作EFI（双击运行）.bat`** (Zero CLI, zero Python):
- **Tab 1**: BCD-lock-safe ESP backup, 2-step removable USB hidden GPT ESP mounting, HP `.contentVisibility` anti-loop mode, SHA-256 verified `NullMothSafe.efi`, zero-API kext fetching, and auto-bundled `RecoveryKit/`.
- **Tab 2 (Dual-Boot & USB Toolbox)**: One-click 8-hour dual-boot UTC clock fix + China NTP, disable Fast Startup, mount/unmount hidden USB ESP, and OpenCore/Panic log extractor.
- **Tab 3**: Built-in 9-Pitfall checklist.

## 3. macOS 26 Recovery Rescue Kit (`installer/recovery-kit/`)

See [`installer/recovery-kit/README.md`](recovery-kit/README.md) (`WTLWireless/recovery-wifi.sh`, `finish-setup.sh`, `reset-to-setup.sh` v2).

---

<a id="简体中文"></a>

# 防踩坑图形化一键安装与多系统管理套件（Windows & macOS · v2.2.0）

> **Windows 与 macOS 双端均为真正独立的原生图形界面应用**，内置全盘多操作系统检测与 OpenCore 引导项自动写入、9 大装机避坑防护与 240Hz 闪烁排查。旧版 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 已标记 **已弃用（Deprecated）**。

## 一、macOS 端：原生 SwiftUI 图形界面 App（`Macos setup tool.app` · v2.2.0）

直接从 [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases) 下载 **`Macos-setup-tool-2.2.0-macos.dmg`** 拖入「应用程序」（完全自包含，内置 `Zfan 3.2.0` 与全套模块），或直接双击仓库内的 **`installer/macos/Macos setup tool.app`**。

**v2.2.0 核心修复与全新能力**：
- **🧭 全盘多操作系统自动检测并写入 OpenCore 引导项**（[`detect-os-entries.py`](macos/detect-os-entries.py)）：
  - 直接通过 macOS IORegistry 精确推导每块 NVMe/SATA 磁盘 GPT 分区的标准 UEFI DevicePath（`PciRoot/Pci/NVMe|Sata/HD(GPT)/...`）。
  - 自动扫描全盘 **macOS**、**Windows**（优先识别 HP 8F06 原版 `bootmgfw-orig.efi`，并对 `bootmgfw.efi` 校验大小与特征防 OpenCore 套娃）及 **Linux**（Ubuntu / Fedora / Arch / Debian / Manjaro / openSUSE / Pop!_OS / NixOS / systemd-boot / rEFInd），去重写入 `Misc -> Entries`！
  - **彻底修复此前升级 ESP 丢 Windows 启动项的 bug**：升级前强制完整继承原有 `Misc -> Entries` / `BlessOverride`、真实 SMBIOS、已安装的 AWDL 版 `WTLWireless.kext`（含 `WTLWirelessAwdlIf`）与用户自定义 `UTBMap.kext`！
- **彻底免疫 GitHub API 403 限流** & **严格区分登录用户 `$SUDO_USER` 权限**。
- **五页现代 SwiftUI 界面**：体检与防踩坑雷达、**多系统引导管理**、一键部署完善、急救与回滚箱、避坑速查百科。

## 二、Windows 端：原生三标签页 WinForms 防踩坑向导（`installer/windows/`）

下载解压本仓库后直接双击 **`installer\windows\安装与制作EFI（双击运行）.bat`**（零命令行、零 Python）：
- **标签页 1**：避开 BCD 文件锁的 ESP 备份、Win11 可移动 U 盘隐藏 GPT ESP 两步法安全写入、HP `.contentVisibility` 防套娃、自动附带 `NullMothSafe.efi` 与 `RecoveryKit/`、零 API 403 驱动拉取。
- **标签页 2（双系统与 U 盘避坑工具箱）**：一键修复双系统 8 小时时间差 + 国内 NTP、一键关闭快速启动、安全挂载/卸载隐藏 U 盘 ESP、一键提取 OpenCore/Panic 日志。
- **标签页 3**：装机 9 大避坑速查清单。

## 三、macOS 26 Recovery 急救包（`installer/recovery-kit/`）

详见 [`installer/recovery-kit/README.md`](recovery-kit/README.md)（`WTLWireless/recovery-wifi.sh`、`finish-setup.sh`、`reset-to-setup.sh` v2）。
