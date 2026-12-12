# 工具箱索引（`tools/`）

本目录汇集了 **@xiaoyizpast** 与 **@Game-5040** 为 HP OMEN 16 (8F06) 编写和维护的全部实用工具（均遵循 MIT 许可，已清理个人硬编码路径）。

> 如需一键构建/部署 EFI 或完善系统，请直接使用全新双击图形化向导 **[`installer/`](../installer/README.md)**。

| 目录 / 文件 | 用途 | 原作者 |
|---|---|---|
| [`display-hidpi/`](display-hidpi/) | **2560×1600@240Hz 真高刷 + Retina HiDPI Display Override** 一键安装/卸载（解锁 1440×900..2048×1280@240Hz） | @xiaoyizpast |
| [`brightness/`](brightness/) | 硬件背光亮度重启记忆 LaunchDaemon（`bl` / `bw` / `ds`） | @Game-5040 |
| [`s5usb/`](s5usb/) | 插 USB 关机变重启诊断工具与 `S5UsbKill.kext` 本地构建/验证脚本 | @Game-5040 |
| [`clamshell/`](clamshell/) | 外接显示器合盖防休眠并自动熄灭内屏背光守护脚本 | @xiaoyizpast |
| [`boot-verbose/`](boot-verbose/) | 一键开关 OpenCore 启动跑码（`-v`） | @Game-5040 |
| [`oc-debug/`](oc-debug/) | OpenCore DEBUG / RELEASE 切换脚本 | @Game-5040 |
| [`oc-fixes/`](oc-fixes/) | 自动为 `config.plist` 补齐 `-vi2c-force-polling` | @Game-5040 |
| [`oc-picker-tidy/`](oc-picker-tidy/) | OpenCore 启动菜单项整理与隐藏杂项 | @Game-5040 |
| [`vi2c-patch/`](vi2c-patch/) | Synaptics I2C 触控板 HID 匹配诊断与修复 | @Game-5040 |
| [`hidpi/`](hidpi/) | macOS CoreGraphics 显示模式底层枚举工具（`modes.c`） | @Game-5040 |
| [`wifi/`](wifi/) | MT7925 命令行按 SSID 连接（`wifi-join.sh`）与热点排障（`wifi-hotspot-debug.sh`） | @Game-5040 |
| [`wifimenu/`](wifimenu/) | 非原生前端备选菜单栏 Wi-Fi App 源码 | @xiaoyizpast |
| [`kexts.json`](kexts.json) | 全平台统一驱动清单（Windows / macOS 部署脚本单一数据源） | @xiaoyizpast |
| [`windows/get-efi.ps1`](windows/get-efi.ps1) | **[已弃用 / Deprecated]** 请改用 `installer/windows/安装与制作EFI（双击运行）.bat` | @xiaoyizpast |
| [`macos/get-efi.sh`](macos/get-efi.sh) | **[已弃用 / Deprecated]** 请改用 `installer/macos/一键部署与系统完善（双击运行）.command` | @xiaoyizpast |
