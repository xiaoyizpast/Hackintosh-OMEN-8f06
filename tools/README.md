[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Utility Toolkits Index (`tools/`)

This directory collects utility scripts and native tools maintained by **@xiaoyizpast** and **@Game-5040** for HP OMEN 16 (Board `8F06`, MIT License, with all personal paths sanitized).

> For turnkey EFI deployment and system setup, use the new double-click GUI wizards in **[`installer/`](../installer/README.md)**.

| Directory / File | Purpose | Original Author |
|---|---|---|
| [`display-hidpi/`](display-hidpi/) | **2560×1600@240Hz + Retina HiDPI Display Override** installer (unlocks `1440×900`..`2048×1280` @ 240Hz) | @xiaoyizpast |
| [`hidpi/`](hidpi/) | **RTX 5070 12 GB Static BAR1 (`test-bar1-16g.sh`)**, safe `nvrm610.conf` cache tuner (`tune-nvrm-conf.sh`, locks `NVMTL_FC_SPEC=0`), macOS 26 blank icon fixer (`fix-nvmtl-icons.sh`), Antigravity anti-VRAM-storm launcher (`antigravity-smooth.sh`), 5 s HiDPI probe (`probe-hidpi.sh`) & CoreGraphics mode enumerator (`modes.c`) | @Game-5040 |
| [`brightness/`](brightness/) | Hardware backlight persistence LaunchDaemon (`bl` / `bw` / `ds`) | @Game-5040 |
| [`s5usb/`](s5usb/) | USB-attached shutdown reboot diagnostics & `S5UsbKill.kext` build/verify helpers | @Game-5040 |
| [`clamshell/`](clamshell/) | Clamshell external-display daemon (disables sleep & turns off internal backlight on lid close) | @xiaoyizpast |
| [`boot-verbose/`](boot-verbose/) | One-click `-v` verbose boot toggle | @Game-5040 |
| [`oc-debug/`](oc-debug/) | Switch between OpenCore DEBUG and RELEASE builds | @Game-5040 |
| [`oc-fixes/`](oc-fixes/) | Ensure `-vi2c-force-polling` is set in `config.plist` | @Game-5040 |
| [`oc-picker-tidy/`](oc-picker-tidy/) | Tidy up OpenCore boot picker entries | @Game-5040 |
| [`vi2c-patch/`](vi2c-patch/) | Synaptics I2C trackpad HID match diagnostics & patcher | @Game-5040 |
| [`wifi/`](wifi/) | MT7925 CLI join (`wifi-join.sh`) & hotspot diagnostics (`wifi-hotspot-debug.sh`) | @Game-5040 |
| [`wifimenu/`](wifimenu/) | Archived menu bar Wi-Fi client source (macOS 26.0 fallback) | @xiaoyizpast |
| [`kexts.json`](kexts.json) | Single-source cross-platform kext manifest for all installers | @xiaoyizpast |
| [`windows/fix-windows-utc-time.ps1`](windows/fix-windows-utc-time.ps1) | Fix Windows + macOS dual-boot 8-hour clock drift (`RealTimeIsUniversal=1` + China NTP) | @xiaoyizpast |
| [`windows/revert-windows-local-time.ps1`](windows/revert-windows-local-time.ps1) | Revert Windows RTC back to default Local Time | @xiaoyizpast |
| [`windows/toggle-usb-esp.ps1`](windows/toggle-usb-esp.ps1) | Safely mount / restore removable USB hidden GPT ESP on Windows 10/11 (avoids VDS error) | @xiaoyizpast |
| [`windows/grab-oc-logs.ps1`](windows/grab-oc-logs.ps1) | Extract `opencore-*.txt` / `panic-*.txt` logs from hidden USB ESP | @xiaoyizpast |
| [`windows/get-efi.ps1`](windows/get-efi.ps1) | **[Deprecated]** Replaced by `installer/windows/安装与制作EFI（双击运行）.bat` | @xiaoyizpast |
| [`macos/get-efi.sh`](macos/get-efi.sh) | **[Deprecated]** See [`installer/README.md`](../installer/README.md) | @xiaoyizpast |

---

<a id="简体中文"></a>

# 工具箱索引（`tools/`）

本目录汇集了 **@xiaoyizpast** 与 **@Game-5040** 为 HP OMEN 16 (8F06) 编写和维护的全部实用工具（均遵循 MIT 许可，已清理个人硬编码路径）。

> 如需一键构建/部署 EFI 或完善系统，请直接使用全新双击图形化向导 **[`installer/`](../installer/README.md)**。

| 目录 / 文件 | 用途 | 原作者 |
|---|---|---|
| [`display-hidpi/`](display-hidpi/) | **2560×1600@240Hz 真高刷 + Retina HiDPI Display Override** 一键安装/卸载（解锁 1440×900..2048×1280@240Hz） | @xiaoyizpast |
| [`hidpi/`](hidpi/) | **RTX 5070 12 GB 16 GB Static BAR1 修复（`test-bar1-16g.sh`）**、安全缓存调优（`tune-nvrm-conf.sh`，锁定 `NVMTL_FC_SPEC=0`）、macOS 26 空白图标修复（`fix-nvmtl-icons.sh`）、Antigravity 防显存风暴启动器（`antigravity-smooth.sh`）、5 秒 HiDPI 探针（`probe-hidpi.sh`）与显示模式枚举（`modes.c`） | @Game-5040 |
| [`brightness/`](brightness/) | 硬件背光亮度重启记忆 LaunchDaemon（`bl` / `bw` / `ds`） | @Game-5040 |
| [`s5usb/`](s5usb/) | 插 USB 关机变重启诊断工具与 `S5UsbKill.kext` 本地构建/验证脚本 | @Game-5040 |
| [`clamshell/`](clamshell/) | 外接显示器合盖防休眠并自动熄灭内屏背光守护脚本 | @xiaoyizpast |
| [`boot-verbose/`](boot-verbose/) | 一键开关 OpenCore 启动跑码（`-v`） | @Game-5040 |
| [`oc-debug/`](oc-debug/) | OpenCore DEBUG / RELEASE 切换脚本 | @Game-5040 |
| [`oc-fixes/`](oc-fixes/) | 自动为 `config.plist` 补齐 `-vi2c-force-polling` | @Game-5040 |
| [`oc-picker-tidy/`](oc-picker-tidy/) | OpenCore 启动菜单项整理与隐藏杂项 | @Game-5040 |
| [`vi2c-patch/`](vi2c-patch/) | Synaptics I2C 触控板 HID 匹配诊断与修复 | @Game-5040 |
| [`wifi/`](wifi/) | MT7925 命令行按 SSID 连接（`wifi-join.sh`）与热点排障（`wifi-hotspot-debug.sh`） | @Game-5040 |
| [`wifimenu/`](wifimenu/) | 非原生前端备选菜单栏 Wi-Fi App 源码 | @xiaoyizpast |
| [`kexts.json`](kexts.json) | 全平台统一驱动清单（Windows / macOS 安装向导单一数据源） | @xiaoyizpast |
| [`windows/fix-windows-utc-time.ps1`](windows/fix-windows-utc-time.ps1) | 一键修复 Windows + macOS 双系统 8 小时时间差（`RealTimeIsUniversal=1` + 国内 NTP） | @xiaoyizpast |
| [`windows/revert-windows-local-time.ps1`](windows/revert-windows-local-time.ps1) | 回滚 Windows 硬件时钟为默认本地时间模式 | @xiaoyizpast |
| [`windows/toggle-usb-esp.ps1`](windows/toggle-usb-esp.ps1) | 安全挂载 / 还原 Win10/11 下可移动 U 盘隐藏 GPT ESP（避开 VDS 报错） | @xiaoyizpast |
| [`windows/grab-oc-logs.ps1`](windows/grab-oc-logs.ps1) | 从隐藏 U 盘 ESP 提取 `opencore-*.txt` / `panic-*.txt` 排障日志 | @xiaoyizpast |
| [`windows/get-efi.ps1`](windows/get-efi.ps1) | **[已弃用 / Deprecated]** 请改用 `installer/windows/安装与制作EFI（双击运行）.bat` | @xiaoyizpast |
| [`macos/get-efi.sh`](macos/get-efi.sh) | **[已弃用 / Deprecated]** 请参阅 [`installer/README.md`](../installer/README.md) | @xiaoyizpast |
