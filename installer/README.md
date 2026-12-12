[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Installers & Recovery Kit

> ⚠️ **Notice**: The macOS one-click GUI app (`Macos setup tool.app`) has been **recalled and removed** because overwriting `EFI/OC/config.plist` without preserving custom `Misc -> Entries` caused the Windows dual-boot entry to disappear on HP 8F06 machines using the `bootmgfw-orig.efi` setup. Do **not** use older copies of `Macos setup tool.app`.

- **Windows GUI Wizard**: [`installer/windows/安装与制作EFI（双击运行）.bat`](windows/安装与制作EFI（双击运行）.bat) (Desktop export, USB build, dual-boot 8-hour clock fix, hidden USB ESP mount, log grabber)
- **macOS 26 Recovery Rescue Kit**: [`installer/recovery-kit/README.md`](recovery-kit/README.md) (`WTLWireless/recovery-wifi.sh`, `finish-setup.sh`, `reset-to-setup.sh` v2)
- **Standalone macOS Module Installers** (safe, do not replace your OpenCore boot entries):
  - Built-in Mic: `sudo bash mic/install.sh`
  - Zfan 3.2.0: Download `Zfan-3.2.0-macos.dmg` from Releases or run `sudo bash zfan/setup.sh`
  - 240Hz Retina HiDPI: `sudo bash tools/display-hidpi/install.sh`
  - Backlight Persistence: `sudo bash tools/brightness/install.sh`
  - Continuity Camera Caps: `bash drivers/continuity-camera-caps/src/install.sh`
  - 10-Band Speaker EQ: `sudo bash audio/install.sh`

---

<a id="简体中文"></a>

# 安装工具与 Recovery 急救包

> ⚠️ **撤回公告**：此前发布的 macOS 一键图形工具（`Macos setup tool.app`）因在升级 ESP 时未保留用户原有 `Misc -> Entries`，会导致使用 `bootmgfw-orig.efi` 方案的 HP 8F06 双系统丢失 Windows 启动项，现已**紧急撤回并下架**。请勿使用旧版 `Macos setup tool.app`。

- **Windows 端图形向导**：[`installer/windows/安装与制作EFI（双击运行）.bat`](windows/安装与制作EFI（双击运行）.bat)（桌面导出 EFI、写 U 盘、双系统 8 小时时间差修复、挂载隐藏 U 盘 ESP、提取 OpenCore 日志）
- **macOS 26 Recovery 急救包**：[`installer/recovery-kit/README.md`](recovery-kit/README.md)（`WTLWireless/recovery-wifi.sh`、`finish-setup.sh`、`reset-to-setup.sh` v2）
- **各独立模块安全安装脚本（不会覆盖 OpenCore 引导项）**：
  - 内置双麦：`sudo bash mic/install.sh`
  - Zfan 3.2.0：从 Releases 下载 `Zfan-3.2.0-macos.dmg` 或运行 `sudo bash zfan/setup.sh`
  - 内屏 240Hz HiDPI：`sudo bash tools/display-hidpi/install.sh`
  - 硬件背光重启记忆：`sudo bash tools/brightness/install.sh`
  - 连续互通相机特效垫片：`bash drivers/continuity-camera-caps/src/install.sh`
  - 扬声器 10 段 EQ：`sudo bash audio/install.sh`
