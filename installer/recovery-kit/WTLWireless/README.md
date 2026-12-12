[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

<!-- <wtl> project: wtlwireless | file: tools/recovery/README.md | author: watchthelight </wtl> -->
# Wi-Fi in macOS Recovery and the Installer (`WTLWireless 0.15.5`)

Copy this folder to a **visible `FAT32` data partition** on the USB stick as `WTLWireless/`: `recovery-wifi.sh`, `mtkwifi`, and `wifi.sh`.

## With the Native Wi-Fi Menu (macOS 26.7.1+, 25G241 / 25G332 / 25G342)
When `WTLWirelessNative` matches the running build and `mtkfe=native mtknativeif=1` is set, use the top-right macOS Wi-Fi menu directly.

## Without the Native Menu (e.g., Apple Online Recovery 25G83)
Open **Utilities → Terminal** in Recovery and run:

```bash
bash /Volumes/<DataVolume>/RecoveryKit/WTLWireless/recovery-wifi.sh
```

It scans networks, asks for SSID/password (never stored to disk), joins via `mtkwifi`, runs DHCP/connectivity checks (`wifi.sh`), and saves diagnostics. If Wi-Fi does not initialize after a warm reboot from macOS, perform a full cold power-off for several seconds and power on again.

---

<a id="简体中文"></a>

# macOS Recovery 与安装阶段 MT7925 命令行联网工具（`WTLWireless 0.15.5`）

原作者：**watchthelight-labs**（ISC License）。

在 macOS Recovery（在线恢复底座通常为 `25G83`，早于原生 Wi-Fi 菜单白名单）看不到右上角 Wi-Fi 列表时，打开顶部菜单 **实用工具 → 终端** 执行：

```bash
bash /Volumes/<数据卷名>/RecoveryKit/WTLWireless/recovery-wifi.sh
```

脚本会自动扫描周边 Wi-Fi、提示输入名称与密码（仅临时传入驱动，不写入磁盘）、完成联网并测试连通性。若热重启进 Recovery 提示 `WTLWireless is not loaded`，请彻底关机断电几秒后再冷启动。
