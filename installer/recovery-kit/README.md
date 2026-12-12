[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# macOS 26 Recovery Rescue Kit (`installer/recovery-kit/`)

Copy this folder (`RecoveryKit`) onto a **visible `FAT32` / `exFAT` data partition** on your macOS installer USB stick (do **not** place it solely inside the hidden EFI partition, as macOS Recovery does not auto-mount hidden ESPs).

> Both our **Windows GUI Wizard** and **macOS GUI App** automatically copy this folder for you when building/exporting an installer EFI.

## Included Rescue Tools

1. **No Wi-Fi Menu in macOS Recovery (`WTLWireless/recovery-wifi.sh`)**:
   - In Recovery → **Utilities → Terminal**, run:
     ```bash
     bash /Volumes/<DataVolume>/RecoveryKit/WTLWireless/recovery-wifi.sh
     ```
   - Scans and joins Wi-Fi via `mtkwifi` (`0.15.5`, ISC license by watchthelight-labs) so online installation can download macOS `26.7.3 (25G342)`.
2. **Bypass Black-Screen Setup Assistant (`finish-setup.sh`, by NullMoth 1401)**:
   - macOS 26 cannot draw the initial Setup Assistant before the NVIDIA driver is installed (pure black screen with cursor only).
   - Boot into Recovery → **Utilities → Terminal** and run:
     ```bash
     bash /Volumes/<DataVolume>/RecoveryKit/finish-setup.sh
     ```
   - Creates a temporary admin account with auto-login so you can reach the desktop and install **NullMoth `3.4.1`** via `1401`.
3. **Reset to Clean Setup Assistant While Keeping NullMoth (`reset-to-setup.sh` v2)**:
   - After NullMoth Metal acceleration is verified working (with FileVault OFF), return to Recovery → **Utilities → Terminal** and run:
     ```bash
     bash /Volumes/<DataVolume>/RecoveryKit/reset-to-setup.sh
     ```
   - Safely removes the temporary account (bypassing macOS 26 Recovery's `dscl -delete` `-14120` permission error) while preserving `AuxiliaryKernelExtensions.kc`, `/Library/NullMoth`, and `KextPolicy` — next boot launches a full GPU-accelerated Setup Assistant with UID `501`.

---

<a id="简体中文"></a>

# macOS 26 Recovery 装机急救包（`installer/recovery-kit/`）

请将本目录（`RecoveryKit`）放在装机 U 盘的**可见 `FAT32` / `exFAT` 数据分区**根目录（**不要只放在隐藏的 EFI 分区中**，因为 macOS Recovery 不会自动挂载隐藏 ESP）。

> 使用本仓库 **Windows / macOS 图形化向导** 导出桌面 EFI 或写入 U 盘时，会自动帮你附带复制本急救包。

## 内含三大避坑急救工具

1. **Recovery 界面没有原生 Wi-Fi 菜单（`WTLWireless/recovery-wifi.sh`）**：
   - 在 Recovery 顶部菜单 **实用工具 → 终端** 执行：
     ```bash
     bash /Volumes/<数据卷名>/RecoveryKit/WTLWireless/recovery-wifi.sh
     ```
   - 自动扫描并交互连接 Wi-Fi（基于 watchthelight-labs `mtkwifi 0.15.5`，ISC 许可），联网在线安装正式版 macOS `26.7.3 (25G342)`。
2. **绕过 macOS 26 无加速首次设置向导黑屏仅光标（`finish-setup.sh`）**：
   - 装完系统首次开机如果全黑只剩鼠标光标，重启进 Recovery → **实用工具 → 终端** 执行：
     ```bash
     bash /Volumes/<数据卷名>/RecoveryKit/finish-setup.sh
     ```
   - 创建临时管理员账号并开启自动登录，重启直进桌面通过 `1401` 安装 **NullMoth `3.4.1`** 显卡驱动。
3. **保留 NullMoth 驱动重进完整设置向导拿 UID 501（`reset-to-setup.sh` v2）**：
   - 确认 Metal 加速已生效且未开启 FileVault 后，回 Recovery → **实用工具 → 终端** 执行：
     ```bash
     bash /Volumes/<数据卷名>/RecoveryKit/reset-to-setup.sh
     ```
   - 已修复 macOS 26 Recovery 中 `dscl -delete` 报 `-14120 (eDSPermissionError)` 的问题，完整保留 `AuxiliaryKernelExtensions.kc`、`/Library/NullMoth` 与 `KextPolicy`，下次开机即可带着完整 RTX 50 加速走完官方全新设置向导。
