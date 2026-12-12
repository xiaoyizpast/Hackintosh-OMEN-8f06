[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Turnkey Double-Click GUI Installers (Windows & macOS · Rebuilt for v2.0.0)

> **Rebuilt from scratch — zero CLI required.** Legacy scripts (`tools/windows/get-efi.ps1` and `tools/macos/get-efi.sh`) are officially **Deprecated**.

## 1. Windows — Double-Click Native GUI Wizard (Fresh Install / USB / Safe ESP)

No Python, Git, or third-party tools required. Extract this repository and double-click:

👉 **[`installer/windows/安装与制作EFI（双击运行）.bat`](windows/安装与制作EFI（双击运行）.bat)**

What the wizard automates:
1. **Hardware & USB Detection**: Checks HP `8F06` board, Ryzen 9 9955HX, RTX 5060/5070, and attached USB drives.
2. **Four Guided Modes**:
   - **Desktop Export (Recommended / Zero Risk)**: Builds a complete EFI into `Desktop\OMEN-8F06-EFI` without touching any disk partition.
   - **Direct USB Drive Write**: Writes directly to a selected USB drive (auto-backups existing EFI first).
   - **Safe Internal ESP Update (Preserves Windows Dual-Boot)**: Auto-zips the entire existing ESP to Desktop, updates **only** `\EFI\OC` and `\EFI\BOOT` (never deletes `\EFI\Microsoft`), optionally adds an OpenCore UEFI boot entry.
   - **HP 8F06 Firmware Compatibility Mode**: Safely copies Windows `bootmgfw.efi` → `bootmgfw-orig.efi` and configures `BlessOverride` so Windows remains bootable from OpenCore if HP BIOS ignores `\EFI\BOOT\BOOTX64.EFI`.
3. **Smart Mirror Fallback & Random SMBIOS**: Tries mirror/direct routes automatically and generates a unique `MacBookPro16,2` Serial / MLB / UUID / ROM (no manual GenSMBIOS needed).

## 2. macOS — Double-Click Guided Assistant (Health Check / One-Click Full Setup / Instant Rollback)

After booting macOS 26.7.3 and installing NullMoth NVIDIA **3.4.1** via [1401](https://github.com/nullmoth/1401), double-click in Finder:

👉 **[`installer/macos/一键部署与系统完善（双击运行）.command`](macos/一键部署与系统完善（双击运行）.command)**

Features:
- **Automatic Health Check** on launch (scans kexts, AirDrop `awdl0`, built-in mic, Zfan 3.1.1, 240Hz HiDPI, backlight persistence, Continuity Camera caps, and Electron flicker pitfalls).
- **One-Click Full Setup (Recommended)**: Auto-backups ESP to Desktop → non-destructively upgrades EFI while **inheriting your existing real SMBIOS** & preserving Windows/Ubuntu → installs Built-in Mic + Zfan 3.1.1 + 240Hz Retina HiDPI + Backlight Persistence + Continuity Camera Caps → clears known flicker flags.
- **Custom Multi-Select**, **One-Click Troubleshooting**, and **One-Click Rollback** from `Desktop/EFI-backup-*.zip`.
- Optional CLI shortcuts:
  ```bash
  bash installer/macos/omen-8f06-assistant.sh --check        # Rootless health check
  bash installer/macos/omen-8f06-assistant.sh --auto         # Non-interactive full setup
  bash installer/macos/omen-8f06-assistant.sh --efi-desktop  # Export complete EFI to Desktop
  ```

## 3. Legacy Scripts Status

- `tools/windows/get-efi.ps1` → **Deprecated**
- `tools/macos/get-efi.sh` → **Deprecated**

---

<a id="简体中文"></a>

# 懒人一键安装与完善向导（Windows & macOS · v2.0.0 全新重构）

> **完全从零重构，告别命令行！** 旧版 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 已正式标记 **已弃用（Deprecated）**。

## 一、Windows 端：双击打开图形向导（装机 / 制作 U 盘 / 安全写 ESP）

无需安装 Python、Git 或任何第三方工具，下载解压本仓库后：

👉 直接双击运行：**[`installer/windows/安装与制作EFI（双击运行）.bat`](windows/安装与制作EFI（双击运行）.bat)**

图形化向导会自动完成：
1. **自动硬件体检**：检测本机是否 HP 8F06 主板、CPU 9955HX 与 RTX 5060/5070 显卡。
2. **四个傻瓜模式单选**：
   - 🟢 **【最推荐】在桌面生成完整 EFI（`OMEN-8F06-EFI`）**：零风险，不触碰任何分区，生成后直接拷入 macOS 安装 U 盘。
   - 🔵 **一键写入指定 U 盘**：下拉选择 U 盘，自动备份原文件并写入。
   - 🟡 **安全写入本机硬盘 ESP（保留 Windows 双系统）**：写入前自动把整份原 ESP 压缩备份至桌面，**绝不删除 `\EFI\Microsoft`**，可选自动添加 OpenCore 启动项。
   - 🟠 **HP 8F06 固件强制兼容模式**：若 BIOS 看不到 OpenCore 再选此项，自动安全备份 `bootmgfw.efi` → `bootmgfw-orig.efi` 并配好 `BlessOverride`。
3. **自动网络容错 + 随机独立 SMBIOS**：默认国内加速线路优先、失败自动切 GitHub 直连；自动生成独立合法 `MacBookPro16,2` 序列号/MLB/UUID/ROM，彻底告别手动 GenSMBIOS。
4. **全程进度条与彩色日志**：实时拉取全部最新 26.7.3 驱动，无需人工干预。

## 二、macOS 端：双击打开图形完善向导（体检 / 升级 EFI / 一键满血 / 秒回滚）

进入 macOS 26.7.3 并通过 [NullMoth 1401](https://github.com/nullmoth/1401) 安装 NVIDIA **3.4.1** 显卡驱动后：

👉 在访达（Finder）中直接双击：**[`installer/macos/一键部署与系统完善（双击运行）.command`](macos/一键部署与系统完善（双击运行）.command)**

打开即自动运行全系统健康体检，并弹出原生 macOS 图形操作菜单：
- 🚀 **一键满血全自动完善（最推荐小白）**：
  - 自动整盘备份原 ESP 至桌面 → 非破坏性升级最新 26.7.3 EFI（**自动继承你本机原有真实序列号**，完整保留 Windows/Ubuntu 引导）
  - 自动安装全套 8F06 核心增强：**内置双麦与 Siri** + **Zfan 3.1.1 控制中心** + **内屏 240Hz Retina HiDPI 缩放** + **硬件背光重启记忆** + **连续互通相机特效与无线桌上视角垫片**
  - 自动清理已知会导致掉帧与 Electron 闪烁的实验参数
- 🧩 **自由勾选安装（多选弹窗）**：按住 `Command ⌘` 任选需要的单个或多个功能（包含可选的扬声器 10 段系统级 EQ）。
- 🩺 **一键排障修复**：自动修复蓝牙 NVRAM、清理 `nvrm610.conf` 雷区、关闭 Dock 放大掉帧、刷新系统音频守护。
- ⏪ **一键从桌面备份回滚 EFI**：自动列出桌面 `EFI-backup-*.zip`，点一下即可把 ESP 无损还原。

> **极客 / 自动化命令行入口**同样支持：
> ```bash
> bash installer/macos/omen-8f06-assistant.sh --check        # 免 root 全系统体检
> bash installer/macos/omen-8f06-assistant.sh --auto         # 一键全自动满血完善
> bash installer/macos/omen-8f06-assistant.sh --efi-desktop  # 仅导出完整 EFI 到桌面
> ```

## 三、旧版脚本状态

- `tools/windows/get-efi.ps1` → **已弃用（Deprecated）**
- `tools/macos/get-efi.sh` → **已弃用（Deprecated）**
