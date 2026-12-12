[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# S5UsbKill — stop macOS from powering back on after shutdown


> **Prebuilt binary:** [`S5UsbKill-1.0.0.zip`](https://github.com/Game-5040/s5usbkill-macos/releases/download/v1.0.0/S5UsbKill-1.0.0.zip) — the built kext, no Xcode needed.


A small Lilu-free kext for Hackintosh laptops whose machine **powers off and then switches itself back on 1–2 seconds later** when a USB device is attached. It does at shutdown time what Windows' USBXHCI driver does: tells every xHCI controller "no wake, go to D3hot".

Tested on: **HP OMEN 16-ap1xxx (board `8F06`), AMD Ryzen 9 9955HX, macOS 26.7.x, OpenCore 1.0.8**.

| | |
|---|---|
| Symptom | Shut down with a mouse / USB stick plugged in → screen goes black, power LED off, then the machine starts again by itself. Unplug the USB device and shutdown is clean. |
| Cause | The firmware arms xHCI wake sources (PME) and macOS never disarms them, because the ACPI `_PTS` path that should do it is not executed on this firmware. |
| Fix | `S5UsbKill.kext` runs a hook on `systemWillShutdown` and clears PME + puts the controllers into D3hot. |
| Result | Shutdown stays off with USB devices attached; reboot still works. |

## Why the ACPI route does not work

I tried the "correct" ACPI fixes first, and proved they are dead code on this machine:

| Attempt | What it did | Result |
|---|---|---|
| SSDT overriding `_PTS` | Clear `PMEE`, write `PME_Status`, set PMCSR to D3hot for all xHCI | no effect |
| GPE0 enable bits | Enable/disable bits for GPE `0x19`/`0x1A` (xHCI PME) | no effect |
| Bridge `_PRW` | Change the root port's wake GPE level from 3 to 0 | no effect |
| `Sleep(2000)` ×4 inside `_PTS` | Deliberately slow down shutdown **if** `_PTS` ran | shutdown was just as fast as before |

The last row is the important one: **macOS never calls `_PTS` when it powers off**, so every ACPI-side write was a no-op. That is why this is a kext.

`docs/FINDINGS.md` has the full evidence trail.

## How it works

1. `IOService` matches the three xHCI devices by PCI name (`pci1022,15b6`, `pci1022,15b7`, `pci1022,15b8`) with a **private `IOMatchCategory`** — without that it fights `AppleUSBXHCI` for the default category and takes the keyboard down with it.
2. In `start()` it joins the power management tree:

   ```cpp
   PMinit();
   provider->joinPMtree(this);
   registerPowerDriver(this, pmStates, 2);
   setProperty("pmTree", kOSBooleanTrue);
   ```

3. On power off, IOKit sends `systemWillShutdown` to services **in the PM tree** — that is the whole trick. `registerSleepWakeInterest` alone is *not* called for power off (verified: the hook never ran, shutdown was instant).
4. `systemWillShutdown` walks the PCI registry, finds every xHCI device and clears its wake configuration:
   - `killMode = 1` (default): clear `PME_En`, write 1 to `PME_Status`, set `PMCSR` to D3hot;
   - `killMode = 2`: additionally stop the controller (`USBCMD.RS = 0`), set port `PLS = Disabled`, clear `PP`.

Mode 1 was enough on this machine; mode 2 is there for boards where the controller itself needs to be quiet.

## Install

### 1. Build (Command Line Tools only — no Xcode)

```bash
cd kext
./build.sh
```

The build script compiles the sources with `-fapple-kext`, links with `ld -r … -kext`, then **checks that `_kmod_info` is present** — OpenCore refuses to inject a kext without it (`OC: Prelinked injection … - Invalid Parameter`), and Apple's linker normally generates that symbol for you.

### 2. Put it into OpenCore

```bash
cp -R kext/S5UsbKill.kext /Volumes/SYSTEM/EFI/OC/Kexts/
```

and add this entry to `Kernel → Add`:

```xml
<dict>
    <key>Arch</key><string>Any</string>
    <key>BundlePath</key><string>S5UsbKill.kext</string>
    <key>Comment</key><string>Shutdown: power down xHCI wake (fix reboot-on-shutdown)</string>
    <key>Enabled</key><true/>
    <key>ExecutablePath</key><string>Contents/MacOS/S5UsbKill</string>
    <key>MaxKernel</key><string></string>
    <key>MinKernel</key><string>25.0.0</string>
    <key>PlistPath</key><string>Contents/Info.plist</string>
</dict>
```

`kext/install.sh` does both steps for you (it backs up `config.plist`, runs `plutil -lint`, and runs `ocvalidate` if it is on `PATH`):

```bash
sudo bash kext/install.sh          # install, killMode = 1
sudo bash kext/install.sh 2        # install, killMode = 2
sudo bash kext/install.sh status
sudo bash kext/install.sh uninstall
```

Reboot afterwards.

## Verify

```bash
# 1. did the kext load and join the power tree?
ioreg -rc S5UsbKill | grep -E "pmTree|pmInterest|killMode|state"

# 2. did the hook actually run?
#    shut down once (with a USB device plugged in), then boot and run:
ioreg -l -w0 | grep -i s5usbkill-ran
```

`s5usbkill-ran` is written at the moment the hook fires, so it only appears **after** a shutdown + boot cycle. `pmInterest = registered` is the prerequisite for being called at all.

`kext/check-ran.sh` prints both, plus which build is installed. `kext/diag.sh` is the "why is it not loading" script (config entry, kext files, loaded state, recent OpenCore log lines).

## Uninstall

```bash
sudo bash kext/install.sh uninstall
```

or remove the kext folder and the `Kernel → Add` entry by hand.

## Notes and limits

- `MinKernel` is `25.0.0` (Darwin) — macOS 26. Lower it if you use it on an older system.
- A whole-config restore (switching OpenCore builds, rolling back an EFI backup) removes the `Kernel → Add` entry, and the machine starts powering on again. That is not the kext breaking; re-run `install.sh`.
- The hook is a "best effort" power-off path: if it is not called, nothing is harmed, shutdown just behaves as before.
- Tested on one machine. The mechanism is generic for xHCI (PCI IDs are just the two extra entries in `IONameMatch`), but the ports-off sequence in mode 2 is hardware specific.

## Related

- Microphone driver for the same laptop: [acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos)
- Full write-up of this machine's macOS 26 setup: [hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)

## License

MIT. See [LICENSE](LICENSE).

---

<a id="简体中文"></a>

# S5UsbKill —— 让 macOS 关机后不再自己上电


> **不想自己编译：** 下载 [`S5UsbKill-1.0.0.zip`](https://github.com/Game-5040/s5usbkill-macos/releases/download/v1.0.0/S5UsbKill-1.0.0.zip)，里面是编译好的 kext。


一台黑苹果笔记本，**插着任意 USB 设备（鼠标、U 盘都算）关机，机器先正常断电、1~2 秒后又自己上电**。拔掉 USB 再关机就一切正常，同一台机器上 Windows 没有这个问题。

这个 kext 把 Windows 的 USBXHCI 驱动在关机时做的事补上：告诉每一个 xHCI 控制器「不要唤醒，进 D3hot」。

测试机：**HP OMEN 16-ap1xxx（主板 `8F06`），AMD Ryzen 9 9955HX，macOS 26.7.x，OpenCore 1.0.8**。

| | |
|---|---|
| 现象 | 插着 USB 关机 → 断电 1~2 秒后自动上电；拔掉 USB 关机 → 干净 |
| 原因 | 固件把 xHCI 的唤醒源（PME）打开后没人关，而 macOS 关机走不到 ACPI `_PTS`，那本该是关它的地方 |
| 做法 | `S5UsbKill.kext` 在 `systemWillShutdown` 里清 PME、把控制器置 D3hot |
| 结果 | 插着 USB 关机也能彻底停住；重启不受影响 |

## 为什么不用 ACPI 解决

我先试的都是"正统"的 ACPI 做法，并证明它们在这台机器上是**死代码**：

| 尝试 | 做了什么 | 结果 |
|---|---|---|
| SSDT 覆盖 `_PTS` | 对全部 xHCI 清 `PMEE`、写 `PME_Status`、PMCSR 置 D3hot | 无效 |
| GPE0 使能位 | 对 GPE `0x19`/`0x1A`（xHCI PME）开关使能位 | 无效 |
| 桥的 `_PRW` | 把根端口的唤醒 GPE 电平从 3 改成 0 | 无效 |
| 在 `_PTS` 里插 `Sleep(2000)` ×4 | 如果 `_PTS` 真被调用，关机应该明显变慢 | **关机速度一点没变** |

最后一行是关键证据：**macOS 关机时根本不调用 `_PTS`**，所以 ACPI 侧写的每一行都是空操作。这也是为什么最后落到 kext。

完整取证过程见 [`docs/FINDINGS.md`](docs/FINDINGS.md)。

## 原理

1. `IOService` 按 PCI 名字匹配三个 xHCI（`pci1022,15b6` / `15b7` / `15b8`），并且**必须带一个私有的 `IOMatchCategory`**——否则会和 `AppleUSBXHCI` 抢默认匹配类别，把键盘鼠标一起搞挂。
2. `start()` 里加入电源管理树：

   ```cpp
   PMinit();
   provider->joinPMtree(this);
   registerPowerDriver(this, pmStates, 2);
   setProperty("pmTree", kOSBooleanTrue);
   ```

3. 关机时 IOKit 只把 `systemWillShutdown` 发给**电源管理树里的服务**——这就是全部诀窍。单用 `registerSleepWakeInterest` 拿不到关机通知（实测钩子从没跑过，关机依旧"秒关"）。
4. `systemWillShutdown` 里遍历 PCI 注册表，找到每个 xHCI 清掉唤醒配置：
   - `killMode = 1`（默认）：清 `PME_En`、向 `PME_Status` 写 1、`PMCSR` 置 D3hot；
   - `killMode = 2`：额外停控制器（`USBCMD.RS = 0`）、端口 `PLS = Disabled`、清 `PP`。

这台机器上档位 1 就够；档位 2 留给"控制器本身也得安静"的主板。

## 安装

### 1. 编译（只要 Command Line Tools，不需要 Xcode）

```bash
cd kext
./build.sh
```

脚本用 `-fapple-kext` 编译、`ld -r … -kext` 链接，然后**检查 `_kmod_info` 是否存在**：OpenCore 会拒绝注入没有这个符号的 kext（报 `OC: Prelinked injection … - Invalid Parameter`），而这个符号平时是苹果链接器帮你生成的。

### 2. 放进 OpenCore

```bash
cp -R kext/S5UsbKill.kext /Volumes/SYSTEM/EFI/OC/Kexts/
```

并在 `Kernel → Add` 加一条：

```xml
<dict>
    <key>Arch</key><string>Any</string>
    <key>BundlePath</key><string>S5UsbKill.kext</string>
    <key>Comment</key><string>Shutdown: power down xHCI wake (fix reboot-on-shutdown)</string>
    <key>Enabled</key><true/>
    <key>ExecutablePath</key><string>Contents/MacOS/S5UsbKill</string>
    <key>MaxKernel</key><string></string>
    <key>MinKernel</key><string>25.0.0</string>
    <key>PlistPath</key><string>Contents/Info.plist</string>
</dict>
```

或者直接用脚本（会备份 `config.plist`、跑 `plutil -lint`，`PATH` 里有 `ocvalidate` 也会跑）：

```bash
sudo bash kext/install.sh          # 安装，killMode = 1
sudo bash kext/install.sh 2        # 安装，killMode = 2
sudo bash kext/install.sh status
sudo bash kext/install.sh uninstall
```

装完重启。

## 验证

```bash
# 1. kext 加载了吗、进电源管理树了吗
ioreg -rc S5UsbKill | grep -E "pmTree|pmInterest|killMode|state"

# 2. 钩子到底跑过没有
#    插着 USB 关机一次，再开机后执行：
ioreg -l -w0 | grep -i s5usbkill-ran
```

`s5usbkill-ran` 是钩子触发那一刻写进去的，所以必须**关机一次再开机**才看得到。`pmInterest = registered` 是"能被叫到"的前提。

`kext/check-ran.sh` 会把这两样连同当前装的是哪个版本一起打出来；`kext/diag.sh` 是"为什么没加载"的诊断脚本（看 config 条目、kext 文件、加载状态、最近的 OpenCore 日志）。

## 卸载

```bash
sudo bash kext/install.sh uninstall
```

或者手动删掉 kext 目录和 `Kernel → Add` 里那一条。

## 注意

- `MinKernel` 是 `25.0.0`（Darwin 版本，对应 macOS 26）。用在更老的系统上要往下调。
- **整份 `config.plist` 被覆盖时（换 OpenCore 版本、回滚 EFI 备份），这条 `Kernel → Add` 会一起消失**，机器又开始自动上电。这不是 kext 坏了，重跑一次 `install.sh` 即可。
- 钩子是"尽力而为"：没被调用也不会造成任何损害，只是关机行为回到原样。
- 只在一台机器上验证过。机制对 xHCI 是通用的（换机器就是把 `IONameMatch` 里的 PCI ID 改掉），但档位 2 的端口关闭序列与硬件相关。

## 相关项目

- 同机型的麦克风驱动：[acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos)
- 这台机器 macOS 26 的完整折腾记录：[hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)

## 许可

MIT，见 [LICENSE](LICENSE)。
