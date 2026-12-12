[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Shutdown Turns Into Reboot: Investigation Findings

The symptom on this machine (HP OMEN 16-ap1xxx, Ryzen 9 9955HX) is: **shutting down with any USB device plugged in powers off for 1–2 seconds and then immediately powers back on**. This document records the root-cause investigation and why every "should have worked" approach failed, to save future investigators wasted detours.

## 1. Isolate the Culprit First

| Check | Result | Conclusion |
|---|---|---|
| Windows on the same machine | Shuts down cleanly | Hardware / firmware itself is fine |
| Unplug all USB devices and shut down | Clean shutdown | Trigger is USB device wake enable (PME) |
| Look for USB wake toggle in BIOS | None (HP OMEN normally locks it out) | Cannot be disabled at firmware level |
| Any `panic` in `nvram -p` | None | Not a kernel panic |

Therefore, the goal is to clear xHCI PME and transition its power state before shutdown.

## 2. ACPI Approaches: Entirely Dead Code

### 2.1 SSDT Override of `_PTS`

Wrote `SSDT-S5USB` taking over via `_PTS → ZPTS` rename, targeting all three xHCI controllers:

- Clear `PMEE` (PME Enable bit in PMCSR)
- Write 1 to `PME_Status` (write-1-to-clear)
- Set PMCSR to D3hot

Result: shutdown behavior was completely unchanged.

### 2.2 GPE0 Enable Bits

In `FADT`, `GPE0_BLK = 0x820`, length 8. Toggled the enable bits for GPE `0x19`/`0x1A` (the xHCI PME GPEs) — also ineffective.

### 2.3 Bridge `_PRW`

Changed root port `GP17`'s `_PRW` wake sleep state from 3 to 0 (so it declares no wake capability) — ineffective.

### 2.4 Decisive Experiment: Add Delay to `_PTS`

Inserted `Sleep(2000)` ×4 at the start of `_PTS(5)` — meaning if this method were executed, shutdown would take at least 8 seconds longer.

Result: **shutdown took the exact same amount of time as before.**

Conclusion: **macOS does not call `_PTS` on shutdown at all.** Every preceding ACPI edit was a no-op — not because the register values were wrong, but because the code never ran.

## 3. Kext Approach: Why It Must Join the Power Management Tree

The first kext revision used `registerSleepWakeInterest()` to receive power notifications. It loaded cleanly with `pmInterest = registered`, yet the shutdown hook was never invoked.

Checking IOKit semantics confirmed: **only services in the power management tree receive `systemWillShutdown` at shutdown.** Thus `start()` must call:

```cpp
PMinit();
provider->joinPMtree(this);
registerPowerDriver(this, pmStates, 2);
```

Once these three lines were added, the hook began firing and the spurious power-on after shutdown disappeared.

## 4. Three Pitfalls in Matching

| Matching Style | Result |
|---|---|
| Direct match on `IOPCIDevice` (`IONameMatch` + default match category) | Hijacks default category; keyboard and mouse completely die, requiring hard power-off |
| Omitting `IOMatchCategory` | Collides with `AppleUSBXHCI`; 0 service instances |
| Attaching to `IOResources` and scanning PCI manually | Loads fine, but never receives shutdown notifications (not on that PM tree branch) |
| **`IONameMatch` + private `IOMatchCategory` + `IOProbeScore 2000`** | All three instances attach; shutdown hook fires normally |

## 5. How to Verify the Hook Actually Ran

On this machine, `IOLog` from the kext **never appears** in `log show` (`log show --predicate 'process == "kernel"'` only shows lines from `IOPCIFamily` itself); writing NVRAM variables late in shutdown also cannot be observed (NVRAM is effectively sealed by that point).

Methods that actually work:

1. **Create a perceptible side effect**: set `debugDelay` (key in `Info.plist`) to `15000`; a visibly slower shutdown proves the hook executed. This criterion cannot be fooled.
2. **Leave breadcrumbs**: write status into IORegistry properties (`s5usbkill-ran` / `s5usbkill-mode`) right before power-off and read them with `ioreg` on the next boot.

Both methods were verified and agreed.

## 6. Kill Mode Selection

- `killMode = 1`: clear `PME_En`, write `PME_Status`, set PMCSR to D3hot. **This mode is already sufficient on this machine.**
- `killMode = 2`: additionally halt the controller (`USBCMD.RS = 0`), set port `PLS = Disabled`, and clear `PP`. Intended for boards where the controller itself must also be silenced.

Note: Mode 2 genuinely halts the USB controller; if firmware still needs it prior to S5 (e.g., certain S5 wake paths on other boards), it may cause side effects — which is why Mode 1 is the default.

---

<a id="简体中文"></a>

# 关机变重启：取证记录

这台机器（HP OMEN 16-ap1xxx，Ryzen 9 9955HX）的症状是：**插着任意 USB 设备关机，断电 1~2 秒后自动上电**。本文记录判定过程，以及每个"看起来该有效"的方向为什么不成立，供后来者少走弯路。

## 1. 先确认是哪个环节

| 检查 | 结果 | 结论 |
|---|---|---|
| Windows 同机行为 | 关机干净 | 硬件/固件本身没问题 |
| 拔掉所有 USB 再关机 | 干净 | 触发源是 USB 设备的唤醒许可（PME） |
| BIOS 里找 USB wake 选项 | 没有（HP OMEN 通常锁死） | 固件层面关不掉 |
| `nvram -p` 有无 `panic` | 没有 | 不是内核崩溃 |

所以目标是：在关机前把 xHCI 的 PME 与电源状态关掉。

## 2. ACPI 路线：全部是死代码

### 2.1 SSDT 覆盖 `_PTS`

写了 `SSDT-S5USB`，通过 `_PTS → ZPTS` 重命名接管，对三个 xHCI：

- 清 `PMEE`（PMCSR 的 PME Enable 位）
- 向 `PME_Status` 写 1（写 1 清除）
- 把 PMCSR 置为 D3hot

结果：关机行为完全不变。

### 2.2 GPE0 使能位

`FADT` 里 `GPE0_BLK = 0x820`、长度 8。尝试对 GPE `0x19`/`0x1A`（xHCI 的 PME GPE）开关使能位，同样无效。

### 2.3 桥的 `_PRW`

把根端口 `GP17` 的 `_PRW` 唤醒 GPE 电平从 3 改成 0（让它"不声明可唤醒"），无效。

### 2.4 决定性实验：给 `_PTS` 加延时

在 `_PTS(5)` 的开头插入 `Sleep(2000)` ×4，也就是"如果这段代码被执行，关机至少要多花 8 秒"。

结果：**关机速度和之前一模一样。**

结论：**macOS 关机时根本没有调用 `_PTS`**。前面所有 ACPI 改动都是空操作，不是"参数写错"，是代码没被执行。

## 3. kext 路线：为什么必须进电源管理树

第一版 kext 用 `registerSleepWakeInterest()` 拿电源通知，加载正常、`pmInterest = registered`，但关机时钩子从没被调用。

翻 IOKit 语义后确认：**关机时只有电源管理树里的服务会收到 `systemWillShutdown`**。所以 `start()` 里必须：

```cpp
PMinit();
provider->joinPMtree(this);
registerPowerDriver(this, pmStates, 2);
```

加完这三行，钩子开始被调用，关机断电问题消失。

## 4. 匹配上的三个坑

| 写法 | 结果 |
|---|---|
| 直接匹配 `IOPCIDevice`（`IONameMatch` + 默认 match category） | 抢走默认类别，键盘鼠标全挂，只能硬断电 |
| 不带 `IOMatchCategory` | 与 `AppleUSBXHCI` 重复匹配，服务 0 实例 |
| 挂 `IOResources` 再自己扫 PCI | 能加载，但拿不到关机通知（不在 PM 树的那条链上） |
| **`IONameMatch` + 私有 `IOMatchCategory` + `IOProbeScore 2000`** | 三实例都在，钩子正常 |

## 5. 怎么知道钩子跑了

这台机器上，kext 里的 `IOLog` **完全不出现在** `log show` 里（`log show --predicate 'process == "kernel"'` 只有 `IOPCIFamily` 自己的行）；关机末期往 NVRAM 写变量也查不到（那时 NVRAM 基本已封存）。

能用的办法：

1. **制造可感知的副作用**：把 `debugDelay`（`Info.plist` 里的键）设成 15000，关机明显变慢 = 钩子被调用。这个判据骗不了人。
2. **留面包屑**：把状态写进 IORegistry 属性（`s5usbkill-ran` / `s5usbkill-mode`），关机前那一刻写入，下次开机 `ioreg` 能读到。

两种都验证过，结果一致。

## 6. 档位选择

- `killMode = 1`：清 `PME_En`、写 `PME_Status`、PMCSR 置 D3hot。**这台机器到这一档就好了。**
- `killMode = 2`：额外停控制器（`USBCMD.RS = 0`）、端口 `PLS = Disabled`、清 `PP`。给"控制器自身也得安静"的主板。

注意：档位 2 会真的把 USB 控制器停掉，如果固件在 S5 之前还要用它（例如某些机器的 S5 唤醒路径），可能有副作用——这也是默认用档位 1 的原因。
