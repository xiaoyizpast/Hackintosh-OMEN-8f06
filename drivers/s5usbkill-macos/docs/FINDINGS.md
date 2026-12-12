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
