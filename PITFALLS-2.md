[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Additional Troubleshooting & Pitfalls (Post-v1)

## 0. CPU Power & Frequency Limiting: Breakthrough Achieved (Updated 2026-12-09)

> **Latest Conclusion**: Earlier assumptions that power/frequency were "unadjustable" were caused by an ACPI WMI deadlock and mistaking EC `0x30` (actually battery `BTPL`) for PL1. On 2026-12-09, by decompiling this machine's BIOS `F.04` DSDT (`\_SB.WMID.GM29`) and testing via PawnIO, **two safe paths requiring no WMI, no SMI, and no P-State table modifications** were found and implemented in **Zfan 2.4.0 / `ECFanPMIO.cpp` 0.2** (compile on macOS with `bash zfan/build.sh`):

| Approach | Result |
|---|---|
| **AMD CPPC `MaxPerf` (`MSR 0xC00102B3 bits[7:0]`)** | ✅ **Highly effective!** Previously only `EPP` (`bits[31:24]`) was modified while `MaxPerf` remained at `226`. Measured behavior across `45–155` is strictly linear: $\text{Freq (MHz)} \approx \text{MaxPerf} \times 28.65$ (error < 0.5%); simultaneously lowering `MinPerf` from `76` to `37` + `EPP=255` drops idle package power from `34–38W` down to `21–22.6W` |
| **Direct EC write to `0x37 (OSPL)` / `0x38 (OSPT)`** | ✅ **Works purely via EC firmware!** After stopping the `HPOmenCap` service and directly writing `0x37/0x38=25` (without issuing SMI `0xB2=0xE4`), an 8-process full load locks steadily at **`24.94–25.12 W`** within 5 seconds (temperature drops to 80°C); `35W` converges to `35.66 W` (75°C) in 3 seconds. `0x38 (OSPT)` enforces the immediate hard cap, while `0x37 (OSPL)` serves as the long-term reference |
| Direct EC write to `0x2A (NSPT)` / `0x2B (NFPT)` | ❌ Ineffective (NVPCF channel; writing 30 still surged to 94.88W / 98°C in testing) |
| BIOS WMI (`\_SB.WMID.WMAA`) | ❌ Synchronous ACPI evaluation inside a kext deadlocks (causes: `EXBU`/`ERAM` declare `Lock` contending for `_GL`, `MUTZ`/`MUTS` wait indefinitely, and `WSMI` contains a `Sleep(5)` loop) |
| Writing the P-State table (MSR `0xC0010064`) | ❌ Frequency does not change and easily causes freezes—**do not touch** |
| Disabling CPB (MSR `0xC0010015`) | ❌ Ineffective on 26.7.2 + 9955HX in testing (still boosts to 5144 MHz under load) |
| SMU Mailbox (fallback) | 🟡 Connectivity confirmed via `PawnIO/RyzenSMU`: `code_name=17` (GraniteRidge), SMU `4.98.27.0`, PCI `0:0:0` SMN `0xC4/0xC8`, `CMD=0x3B10524 / RSP=0x3B10570 / ARGS=0x3B10A40` |

**9955HX Single-Core `CPPC MaxPerf` Measured Calibration Table** (`PSTATE_0 FID=500 → 2500 MHz`, `CAP1`: `lowest=37, low_nl=45, nominal=76, highest=226`):

| `MaxPerf` | 37 | 45 | 60 | 76 | 95 | 115 | 135 | 155 | 175–226 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Measured 1-Core MHz** | 608 | 1286 | 1716 | 2187 | 2723 | 3299 | 3867 | 4436 | 4710–4711 |
| **1-Core Package W / Temp** | 21.9W / 83°C | 22.3W / 80°C | 22.5W / 78°C | 23.0W / 76°C | 25.1W / 76°C | 27.9W / 74°C | 32.2W / 74°C | 39.7W / 83°C | ~43.5W / 88°C |

*(Note: The measurements above were taken in an elevated Windows environment via PawnIO with `HPOmenCap` disabled; on macOS, compile with `bash zfan/build.sh`, reboot to load `ECFanPMIO.kext 0.2`, and verify using `sysctl kern.cppc kern.ecpl kern.cpupower`.)*

---

This document records new issues encountered **after the v1 release** along with their workarounds. Fan, frequency, and power limit control are provided by the companion **Zfan** tool; see [zfan/README.md](zfan/README.md).

---

## 1. Inconsistent Memory Capacity Reporting

**Symptoms**

- Some monitoring tools report 16 GB, even though the machine physically has 32 GB
- `hw.physmem` reports only 2 GB
- `hw.usermem` reports a negative value

**Measured Output**

```bash
sysctl -n hw.memsize     # 34359738368 (32 GB, accurate)
system_profiler SPMemoryDataType   # 2 × 16 GB SK Hynix 5600 MHz
```

**Conclusion**

- Trust `hw.memsize` and "About This Mac"
- `hw.physmem` and `hw.usermem` are unreliable under AMD + OpenCore due to XNU statistics compatibility issues
- Tools that read only a single SMBIOS Type 17 entry will erroneously report 16 GB

---

## 2. Real-Time CPU Frequency Unavailable

**Symptoms**

```bash
sysctl hw.cpufrequency      # Fixed at 2500000000 (2.5 GHz), does not change under load
```

macOS does not expose a built-in real-time CPU frequency interface on this platform.

**Viable Approaches**

| Approach | Notes |
|---|---|
| AMD Power Gadget | Only out-of-the-box readable tool; displays per-core frequency |
| Custom read-only kext + APERF/MPERF | Read MSR `0xE7` / `0xE8`, multiply ratio by nominal frequency |

**Risk**: Not all platforms implement both MSRs and `rdmsr` may trigger a `#GP` fault. Only read them on manual invocation—do not read automatically at boot.

---

## 3. CPU Power Consumption: Using RAPL

AMD supports RAPL energy counters:

| MSR | Meaning |
|---|---|
| `0xC0010299` | Energy unit (`bits 12:8`) |
| `0xC001029A` | Core energy |
| `0xC001029B` | Package energy |

Compute the difference between two samples:

```
Power (W) = (E1 - E0) / (2^unit) / sample_interval_seconds
```

These are also read-only MSRs; manual on-demand sampling is recommended.

---

## 4. Missing GPU Telemetry

The NullMoth driver only exposes:

- `Device Utilization %`
- `GPU Memory Utilization %`
- VRAM statistics (`inUseVidMemoryBytes`, `vramFreeBytes`)

It does **not** expose core clock, memory clock, or board power.

GPU temperature can be read from EC `0xB7` (sensor register only; independent of fan control).

---

## 5. Power Limit Low-Level Reverse Engineering: `GM29` Writes EC `0x37/0x38` First, Then Triggers SMI (Revised 2026-12-09)

Referencing Windows-side open-source implementations ([OmenSuperHub](https://github.com/breadeding/OmenSuperHub), [OmenXHub](https://github.com/MasonDye/OmenXHub)):

```csharp
// OSPT (byte[0]) + OSPL (byte[1])
SendOmenBiosWmi(0x29, new byte[] { value, value, 0xFF, 0xFF }, 0);
// PL4
SendOmenBiosWmi(0x29, new byte[] { 0xFF, 0xFF, value, 0xFF }, 0);
// TPP
SendOmenBiosWmi(0x29, new byte[] { 0xFF, 0xFF, 0xFF, value }, 0);
```

After decompiling the 8F06 (BIOS `F.04`) DSDT, the actual logic of `\_SB.WMID.WMAA` → `HWMC` → **`GM29`** is:

1. `byte[0] != 0xFF` → directly writes **EC `0x38` (`OSPT`)**
2. `byte[1] != 0xFF` → directly writes **EC `0x37` (`OSPL`)** (adjacent `0x39` is `OFPT`; `H2RA` MMIO mirror is at `0xFE700000 + 0x337/0x338/0x339`)
3. `byte[3] < 0xFF` → writes `NPCF.DATP`, CMOS `0x2A`, and issues `Notify(NPCF, 0xC0)`
4. Calls `WSMI(0x00020008, 0x29, 0x04, 0, 0)`: populates `EXBU` (ACPI NVS shared memory), writes IO **`0xB2 = 0xE4`**, and polls until `AREF != 0x55AA55AA` (up to 50 × `Sleep(5)`)

**Root Cause of Deadlock**: Both `EXBU` and `ERAM` are declared with the `Lock` flag (implicitly contending for `_GL`), and `WMAA` (`Serialized`) nests `Acquire(MUTZ, 0xFFFF)` and `Acquire(MUTS, 0xFFFF)` in addition to the `Sleep(5)` polling loop.

**Measured Conclusion**: **Neither `WMAA` nor SMI is needed**—after disabling `HPOmenCap`, directly writing EC `0x37/0x38` takes effect in EC firmware (`0x38 OSPT` applies the immediate hard lock; `25W` locks steadily at `25.0 ± 0.1W`, `35W` converges to `35.66W`, and `45W` allows brief boosts up to ~80W). This is now integrated into `ECFanPMIO.cpp` 0.2 as `kern.ecpl` / `kern.ecpl_set`.

---

## 6. Modifying the P-State Table Is Ineffective and Dangerous

Reading the P-State table starting at MSR `0xC0010064` shows only two states on this machine:

| P-State | FID | DID | Decoded |
|---|---|---|---|
| P0 | 244 | 1 | 6100 MHz (actually capped to 5.5 GHz by SMU) |
| P1 | 195 | 1 | 4875 MHz |

After changing P0's FID to 188 (4.7 GHz):

- Frequency reported by APG **did not change**
- System freezes occurred

**Reason**: Actual Zen 5 frequencies are controlled by **SMU firmware**; the SMU ignores OS edits to the P-State MSR table, and writing mismatched frequency/voltage values across all cores can immediately hang the system.

**Conclusion**: Do not write to the P-State table.

---

## 7. EPP Is Adjustable, but Does Not Cap Frequency

The `AMDRyzenCPUPowerManagement` UserClient exposes:

| Selector | Purpose |
|---|---|
| 23 | Read state `[enabled, eppValue]` |
| 24 | Enable / disable |
| 25 | Set EPP (0–255) |

In testing, EPP only influences boost preference; single-core boost still reaches 5.5 GHz.

In testing, **disabling CPB** also fails to cap frequency (load still hits 5144 MHz); see Section 20 for details.

---

## 8. Windows Driver Load Failure

RWEverything's kernel driver is unsigned and gets blocked on Windows 11 with HVCI / Driver Signature Enforcement enabled.

Alternatives:

- **PawnIO** (signed driver, bundled with UXTU)
- **HWiNFO** (sensor readings without manually installing unsigned drivers)
- **UXTU** (SMU-side power/frequency tuning; some models support `max-cpuclk`)

---

## 9. Tools and Source Code References

| Project | Purpose |
|---|---|
| [OmenSuperHub](https://github.com/breadeding/OmenSuperHub) | Windows-side PL/TGP/fan implementation reference |
| [OmenXHub](https://github.com/MasonDye/OmenXHub) | Same as above, C# implementation |
| [UXTU](https://github.com/JamesCJ60/Universal-x86-Tuning-Utility) | SMU tuning utility, including `max-cpuclk` command |
| [RyzenAdj](https://github.com/FlyGoat/RyzenAdj) | Linux-side SMU tuning reference |

---

## 10. Summary of Conclusions (Updated 2026-12-09)

| Requirement | Conclusion |
|---|---|
| Read CPU frequency | APG or `kern.cpufreq` (APERF/MPERF) |
| Read CPU power | `kern.cpupower` (RAPL) |
| Read GPU power/frequency | Not exposed by driver; not feasible |
| **Set power limit** | **✅ Direct EC write to `0x37/0x38` (`kern.ecpl_set`, no WMI/SMI needed; see Sections 0 & 5)** |
| **Precise frequency cap** | **✅ All-core write to `MSR_AMD_CPPC_REQ` (`0xC00102B3`) `MaxPerf` (`kern.cppc_set`, automatic SMU voltage scaling; see Section 0)** |
| Edit P-State table / disable CPB | ❌ Ineffective or crash-prone; do not use |

---

# How to Obtain Required Files

## OpenCore and Common Kexts

```bash
# OpenCore
curl -L -o OpenCore.zip https://github.com/acidanthera/OpenCorePkg/releases/latest/download/OpenCore-1.0.9-RELEASE.zip

# Lilu / WhateverGreen / AppleALC
curl -L -o Lilu.zip https://github.com/acidanthera/Lilu/releases/latest/download/Lilu-1.6.9-RELEASE.zip
curl -L -o WEG.zip  https://github.com/acidanthera/WhateverGreen/releases/latest/download/WhateverGreen-1.6.9-RELEASE.zip
curl -L -o ALC.zip  https://github.com/acidanthera/AppleALC/releases/latest/download/AppleALC-1.9.4-RELEASE.zip

# VirtualSMC (this machine uses 1.3.9; SMCSuperIO taken from 1.3.8)
curl -L -o VirtualSMC.zip https://github.com/acidanthera/VirtualSMC/releases/download/1.3.8/VirtualSMC-1.3.8-RELEASE.zip
```

> `fetch-kexts.sh` / `fetch-kexts.py` in the repository root are already organized according to the sources above and can be run directly.

## Drivers Not Included in This Repository

| Driver | How to Obtain |
|---|---|
| NullMoth NVIDIA Driver 2.8.1 | Obtain from official NullMoth / 1401 release channels; not redistributed in this repo |
| SMCAMDProcessor 3.34.0 (with CPPC) | Private build, closed source; obtain from your EFI source |
| AMD Power Gadget | Bundled with the SMCAMDProcessor release package |

## Windows-Side Tools

| Tool | URL |
|---|---|
| HWiNFO | https://www.hwinfo.com/download/ |
| PawnIO | https://pawnio.eu/ |
| OmenSuperHub | https://github.com/breadeding/OmenSuperHub/releases |
| OmenXHub | https://github.com/MasonDye/OmenXHub/releases |
| UXTU | https://github.com/JamesCJ60/Universal-x86-Tuning-Utility/releases |

## Verification

After downloading, verify the packages:

```bash
unzip -l VirtualSMC.zip | head
/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' VirtualSMC.kext/Contents/Info.plist
```

Ensure kext versions match the `MinKernel` / `MaxKernel` entries in your OpenCore configuration to avoid load failures.

## 16. Kernel `printf` Does Not Support `%f`

`kern.cpufreq` / `kern.cpupower` kept returning `"f"`. The root cause was not a buffer bug, but that **kernel `snprintf` does not support floating-point format specifiers**: `"%.0f"` literally outputs only the trailing `f`.

Fix: convert all formatting to integers.

```c
snprintf(out, sizeof(out), "%u", (unsigned)(mhz + 0.5));
unsigned mw = (unsigned)(watts * 1000.0 + 0.5);
snprintf(out, sizeof(out), "%u.%03u", mw / 1000, mw % 1000);
```

Verified output: `kern.cpufreq: 5038`, `kern.cpupower: 55.021`.

## 17. Suppressing macOS Firmware Updates

Setting `PlatformInfo → Generic → MaxBIOSVersion = true` forces `BIOSVersion` to `9999.999.999.999.999`, preventing macOS from offering or attempting firmware flashes.

Verification:

```bash
system_profiler SPHardwareDataType | grep "System Firmware Version"
# 9999.999.999.999.999
```

## 18. Upgrading to 26.7.2 and Native Wi-Fi

- Installer package: Apple catalog `142-50020` (BUILD 25G332, 18.4 GB)
- `softwareupdate --fetch-full-installer` falsely reports success while creating only a 29 MB stub; downloading `InstallAssistant.pkg` directly from the catalog and running `installer -pkg` is reliable
- If disk space is tight, place the installer `.app` on a separate APFS volume (`disk0s9`); do not disturb the space ahead of the APFS container
- Native Wi-Fi requires **MtkWlanNative 0.4.15** + `mtkfe=native mtknativeif=1`
- On 26.7.2, once `MtkWlanNative` loads, `system_profiler SPAirPortDataType` displays "Third-Party Wireless Card / MtkWlanNative 0.4.15", with `en1` as the Wi-Fi interface
- macOS 26.0 lacks the native panel; use the archived `wifi-menu/` as a fallback frontend

## 19. Manually Installing Command Line Tools

When `softwareupdate --download "Command Line Tools for Xcode-26.6"` stalls with no progress for an extended period, fetch the packages directly from Apple's software update catalog (product `140-17812`):

```bash
BASE="https://swcdn.apple.com/content/downloads/33/19/140-17812-A_21ZLMMLY4E/zu3xwktttpoe71qiawhzgzvqss6rovawsa"
curl -L -O "$BASE/CLTools_Executables_Universal.pkg"
curl -L -O "$BASE/CLTools_macOS_SDK.pkg"
curl -L -O "$BASE/CLTools_macOSNMOS_SDK.pkg"
curl -L -O "$BASE/CLTools_SwiftBackDeploy.pkg"
sudo installer -pkg CLTools_Executables_Universal.pkg -target /
# Install the remaining three packages in the same order
```

After installation, `xcode-select -p` should point to `/Library/Developer/CommandLineTools`.

## 20. Measured Results: CPB / EPP Cannot Cap Frequency

Load test on macOS 26.7.2 + Ryzen 9 9955HX (multi-core `yes`):

| Setting | Peak Frequency Under Load |
|---|---|
| EPP = 255 (Power Saving) | **5070 MHz** |
| EPP = 128 (Balanced) | **4777 MHz** |
| CPB off | **5144 MHz** |

Original conclusions:

- EPP only affects boost preference (`MSR 0xC00102B3 bits[31:24]`), while `MaxPerf` remains at `226`, so it cannot cap peak frequency
- `CPB off` (`MSR 0xC0010015 bit25`) does not cap boost frequency on this Zen 5 CPU

> **2026-12-09 Addendum**: Writing **`MSR_AMD_CPPC_REQ` (`0xC00102B3`) `bits[7:0] (MaxPerf)`** accurately hard-caps single- and multi-core frequency (the SMU handles safe voltage scaling automatically, with no P-State edits), and direct writes to **EC `0x37/0x38`** hard-cap the power limit. Both are integrated into **Zfan 2.4.0**; see [Section 0](#0-cpu-power--frequency-limiting-breakthrough-achieved-updated-2026-12-09).

---

<a id="简体中文"></a>

# 新增踩坑记录（v1 之后）

## 0. CPU 功耗与频率限制：已突破（2026-12-09 更新）

> **最新结论**：此前认为「不可调整」是因为 ACPI WMI 死锁、以及误将 EC `0x30`（实为电池 `BTPL`）当作 PL1。2026-12-09 通过反编译本机 BIOS `F.04` DSDT（`\_SB.WMID.GM29`）与 PawnIO 实测，已找到**两条无需 WMI、无需 SMI、无需改 P-State 表的安全路径**，并已写入 **Zfan 2.4.0 / `ECFanPMIO.cpp` 0.2**（需在 macOS 下 `bash zfan/build.sh` 编译）：

| 手段 | 结果 |
|---|---|
| **AMD CPPC `MaxPerf`（`MSR 0xC00102B3 bits[7:0]`）** | ✅ **强力生效！** 此前只改了 `EPP`（`bits[31:24]`），`MaxPerf` 仍停在 `226`。实测 `45–155` 区间严格线性：$\text{Freq (MHz)} \approx \text{MaxPerf} \times 28.65$（误差 < 0.5%）；同时 `MinPerf` 从 `76` 降到 `37` + `EPP=255` 可将空载从 `34–38W` 压到 `21–22.6W` |
| **纯写 EC `0x37 (OSPL)` / `0x38 (OSPT)`** | ✅ **纯 EC 固件生效！** 停用 `HPOmenCap` 服务后直接写 `0x37/0x38=25`（不发 SMI `0xB2=0xE4`），8 进程满载 5 秒稳锁 **`24.94–25.12 W`**（温度倒降至 80°C）；`35W` 3 秒收敛到 `35.66 W`（75°C）。其中 `0x38 (OSPT)` 负责立即硬锁，`0x37 (OSPL)` 为长时参考 |
| 纯写 EC `0x2A (NSPT)` / `0x2B (NFPT)` | ❌ 无效（NVPCF 通道，实测写 30 仍冲 94.88W / 98°C） |
| BIOS WMI（`\_SB.WMID.WMAA`） | ❌ kext 内同步求值 ACPI 会死锁（原因：`EXBU`/`ERAM` 带 `Lock` 抢 `_GL`、`MUTZ`/`MUTS` 无限等待、`WSMI` 含 `Sleep(5)` 循环） |
| 写 P-State 表（MSR `0xC0010064`） | ❌ 改完频率不变且易死机，**不要碰** |
| 关闭 CPB（MSR `0xC0010015`） | ❌ 26.7.2 + 9955HX 实测无效（负载仍到 5144 MHz） |
| SMU Mailbox（兜底） | 🟡 已通过 `PawnIO/RyzenSMU` 确认连通：`code_name=17`（GraniteRidge），SMU `4.98.27.0`，PCI `0:0:0` SMN `0xC4/0xC8`，`CMD=0x3B10524 / RSP=0x3B10570 / ARGS=0x3B10A40` |

**9955HX 单核 `CPPC MaxPerf` 实测标定表**（`PSTATE_0 FID=500 → 2500 MHz`，`CAP1`: `lowest=37, low_nl=45, nominal=76, highest=226`）：

| `MaxPerf` | 37 | 45 | 60 | 76 | 95 | 115 | 135 | 155 | 175–226 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **实测单核 MHz** | 608 | 1286 | 1716 | 2187 | 2723 | 3299 | 3867 | 4436 | 4710–4711 |
| **单核整包 W / 温度** | 21.9W / 83°C | 22.3W / 80°C | 22.5W / 78°C | 23.0W / 76°C | 25.1W / 76°C | 27.9W / 74°C | 32.2W / 74°C | 39.7W / 83°C | ~43.5W / 88°C |

*(注：以上数据为 Windows 管理员环境经 PawnIO 实测，停用 `HPOmenCap` 验证；macOS 端请在 `bash zfan/build.sh` 编译并重启加载 `ECFanPMIO.kext 0.2` 后用 `sysctl kern.cppc kern.ecpl kern.cpupower` 复核。)*

---

本文记录 **v1 发布之后**新遇到的问题与处理方式。风扇 / 频率 / 功耗墙控制由配套的 **Zfan** 提供，见 [zfan/README.md](zfan/README.md)。

---

## 1. 内存容量显示不一致

**现象**

- 某些监控工具显示 16 GB，但机器实际是 32 GB
- `hw.physmem` 只有 2 GB
- `hw.usermem` 是负数

**实测**

```bash
sysctl -n hw.memsize     # 34359738368（32 GB，正确）
system_profiler SPMemoryDataType   # 2 × 16 GB SK Hynix 5600 MHz
```

**结论**

- 以 `hw.memsize` / 「关于本机」为准
- `hw.physmem`、`hw.usermem` 在 AMD + OpenCore 下不可信，属于 XNU 统计适配问题
- 工具若只读单条 SMBIOS Type 17，会误显示 16 GB

---

## 2. CPU 实时频率读不到

**现象**

```bash
sysctl hw.cpufrequency      # 固定 2500000000（2.5 GHz），不随负载变化
```

系统没有暴露实时频率的接口。

**可行方式**

| 方式 | 说明 |
|---|---|
| AMD Power Gadget | 唯一开箱可读，显示每核频率 |
| 自建只读 kext + APERF/MPERF | 读 MSR `0xE7` / `0xE8`，比值 × 标称频率 |

**风险**：并非所有平台都实现这两个 MSR，`rdmsr` 可能触发 #GP，建议只在手动触发时读取，不要开机自动读。

---

## 3. CPU 功耗：用 RAPL

AMD 支持 RAPL 能量计数：

| MSR | 含义 |
|---|---|
| `0xC0010299` | 能量单位（`bits 12:8`） |
| `0xC001029A` | 核心能量 |
| `0xC001029B` | 封装能量 |

两次采样求差：

```
功率(W) = (E1 - E0) / (2^unit) / 采样秒数
```

同样属于只读 MSR，建议手动触发。

---

## 4. GPU 遥测缺失

NullMoth 驱动只暴露：

- `Device Utilization %`
- `GPU Memory Utilization %`
- 显存相关统计（`inUseVidMemoryBytes`、`vramFreeBytes`）

**没有** core clock、memory clock、board power。

GPU 温度可从 EC `0xB7` 读取（这是传感器，不属于风扇控制）。

---

## 5. 功耗墙底层逆向：`GM29` 先写 EC `0x37/0x38`，再发 SMI（2026-12-09 修正）

参考 Windows 侧开源实现（[OmenSuperHub](https://github.com/breadeding/OmenSuperHub)、[OmenXHub](https://github.com/MasonDye/OmenXHub)）：

```csharp
// OSPT (byte[0]) + OSPL (byte[1])
SendOmenBiosWmi(0x29, new byte[] { value, value, 0xFF, 0xFF }, 0);
// PL4
SendOmenBiosWmi(0x29, new byte[] { 0xFF, 0xFF, value, 0xFF }, 0);
// TPP
SendOmenBiosWmi(0x29, new byte[] { 0xFF, 0xFF, 0xFF, value }, 0);
```

反编译 8F06（BIOS `F.04`）DSDT 后，`\_SB.WMID.WMAA` → `HWMC` → **`GM29`** 的真实逻辑为：

1. `byte[0] != 0xFF` → 直接写 **EC `0x38`（`OSPT`）**
2. `byte[1] != 0xFF` → 直接写 **EC `0x37`（`OSPL`）**（旁 `0x39` 为 `OFPT`；`H2RA` MMIO 镜像为 `0xFE700000 + 0x337/0x338/0x339`）
3. `byte[3] < 0xFF` → 写 `NPCF.DATP`、CMOS `0x2A`，并发 `Notify(NPCF, 0xC0)`
4. 调用 `WSMI(0x00020008, 0x29, 0x04, 0, 0)`：填充 `EXBU`（ACPI NVS 共享内存），写 IO **`0xB2 = 0xE4`** 并轮询 `AREF != 0x55AA55AA`（最多 50 × `Sleep(5)`）

**死锁原因**：`EXBU` 与 `ERAM` 均声明了 `Lock` 标志（隐式抢 `_GL`），且 `WMAA`（`Serialized`）嵌套 `Acquire(MUTZ, 0xFFFF)` 与 `Acquire(MUTS, 0xFFFF)`，外加 `Sleep(5)` 循环。

**实测结论**：**无需调用 `WMAA`，也无需发 SMI**——停用 `HPOmenCap` 后直接写 EC `0x37/0x38` 即可由 EC 固件生效（`0x38 OSPT` 负责立即硬锁；`25W` 稳锁 `25.0 ± 0.1W`，`35W` 收敛到 `35.66W`，`45W` 允许短时冲高至 ~80W）。现已集成进 `ECFanPMIO.cpp` 0.2 的 `kern.ecpl` / `kern.ecpl_set`。

---

## 6. 改 P-State 表无效且危险

读取 MSR `0xC0010064` 起的表，本机只有两档：

| P-State | FID | DID | 解码 |
|---|---|---|---|
| P0 | 244 | 1 | 6100 MHz（SMU 实际限到 5.5） |
| P1 | 195 | 1 | 4875 MHz |

把 P0 的 FID 改成 188（4.7 GHz）后：

- APG 频率**没有变化**
- 曾出现死机

**原因**：Zen 5 的实际频率由 **SMU 固件**控制，操作系统改 MSR 表它不认；频率/电压不配套时全核写入会直接挂死。

**结论**：不要写 P-State 表。

---

## 7. EPP 可调，但不封顶

`AMDRyzenCPUPowerManagement` 的 UserClient 提供：

| selector | 作用 |
|---|---|
| 23 | 读状态 `[enabled, eppValue]` |
| 24 | 启用/关闭 |
| 25 | 设置 EPP（0–255） |

实测 EPP 只影响加速偏好，单核仍会冲到 5.5 GHz。

实测 **关闭 CPB** 也不能封顶（负载仍到 5144 MHz）；详见第 20 节。

---

## 8. Windows 驱动加载失败

RWEverything 的内核驱动未签名，在开启 HVCI / 驱动签名强制的 Windows 11 上会被拦截。

替代方案：

- **PawnIO**（签名驱动，UXTU 自带）
- **HWiNFO**（传感器读取，不需要自装驱动）
- **UXTU**（SMU 侧调功耗/频率，部分机型支持 `max-cpuclk`）

---

## 9. 工具与源码参考

| 项目 | 用途 |
|---|---|
| [OmenSuperHub](https://github.com/breadeding/OmenSuperHub) | Windows 侧 PL/TGP/风扇实现参考 |
| [OmenXHub](https://github.com/MasonDye/OmenXHub) | 同上，C# 实现 |
| [UXTU](https://github.com/JamesCJ60/Universal-x86-Tuning-Utility) | SMU 调参，含 `max-cpuclk` 命令 |
| [RyzenAdj](https://github.com/FlyGoat/RyzenAdj) | Linux 侧 SMU 调参参考 |

---

## 10. 结论汇总（2026-12-09 更新）

| 需求 | 结论 |
|---|---|
| 读 CPU 频率 | APG 或 `kern.cpufreq`（APERF/MPERF） |
| 读 CPU 功耗 | `kern.cpupower`（RAPL） |
| 读 GPU 功耗/频率 | 驱动不暴露，不可行 |
| **设功耗墙** | **✅ 纯写 EC `0x37/0x38`（`kern.ecpl_set`，无需 WMI/SMI，见第 0 / 5 节）** |
| **精确限频** | **✅ 全核写 `MSR_AMD_CPPC_REQ` (`0xC00102B3`) `MaxPerf`（`kern.cppc_set`，SMU 自动配压，见第 0 节）** |
| 改 P-State 表 / 关 CPB | ❌ 无效或易死机，勿用 |

---

# 文件获取方式

## OpenCore 与常用 kext

```bash
# OpenCore
curl -L -o OpenCore.zip https://github.com/acidanthera/OpenCorePkg/releases/latest/download/OpenCore-1.0.9-RELEASE.zip

# Lilu / WhateverGreen / AppleALC
curl -L -o Lilu.zip https://github.com/acidanthera/Lilu/releases/latest/download/Lilu-1.6.9-RELEASE.zip
curl -L -o WEG.zip  https://github.com/acidanthera/WhateverGreen/releases/latest/download/WhateverGreen-1.6.9-RELEASE.zip
curl -L -o ALC.zip  https://github.com/acidanthera/AppleALC/releases/latest/download/AppleALC-1.9.4-RELEASE.zip

# VirtualSMC（本机使用 1.3.9，SMCSuperIO 取 1.3.8）
curl -L -o VirtualSMC.zip https://github.com/acidanthera/VirtualSMC/releases/download/1.3.8/VirtualSMC-1.3.8-RELEASE.zip
```

> 本仓库根目录的 `fetch-kexts.sh` / `fetch-kexts.py` 已按上述来源整理，可直接运行。

## 不在本仓库的驱动

| 驱动 | 获取方式 |
|---|---|
| NullMoth NVIDIA 驱动 2.8.1 | 从 NullMoth / 1401 官方发布渠道获取，本仓库不提供 |
| SMCAMDProcessor 3.34.0（含 CPPC） | 私有构建，源码未公开；从你的 EFI 来源获取 |
| AMD Power Gadget | 随 SMCAMDProcessor 发布包提供 |

## Windows 侧工具

| 工具 | 地址 |
|---|---|
| HWiNFO | https://www.hwinfo.com/download/ |
| PawnIO | https://pawnio.eu/ |
| OmenSuperHub | https://github.com/breadeding/OmenSuperHub/releases |
| OmenXHub | https://github.com/MasonDye/OmenXHub/releases |
| UXTU | https://github.com/JamesCJ60/Universal-x86-Tuning-Utility/releases |

## 校验

下载后建议核对：

```bash
unzip -l VirtualSMC.zip | head
/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' VirtualSMC.kext/Contents/Info.plist
```

kext 版本需与 OpenCore 配置中的 `MinKernel` / `MaxKernel` 匹配，避免加载失败。

## 16. 内核 printf 不支持 `%f`

`kern.cpufreq` / `kern.cpupower` 一直返回 `"f"`，根因不是缓冲区，而是**内核 `snprintf` 不支持浮点格式**：`"%.0f"` 只输出了格式串末尾的 `f`。

修复：全部改成整数格式化。

```c
snprintf(out, sizeof(out), "%u", (unsigned)(mhz + 0.5));
unsigned mw = (unsigned)(watts * 1000.0 + 0.5);
snprintf(out, sizeof(out), "%u.%03u", mw / 1000, mw % 1000);
```

验证输出：`kern.cpufreq: 5038`、`kern.cpupower: 55.021`。

## 17. 屏蔽 macOS 固件更新

`PlatformInfo → Generic → MaxBIOSVersion = true` 会把 `BIOSVersion` 强制设为
`9999.999.999.999.999`，系统不再推送或尝试刷写固件。

验证：

```bash
system_profiler SPHardwareDataType | grep "System Firmware Version"
# 9999.999.999.999.999
```

## 18. 26.7.2 升级与原生 Wi-Fi

- 安装包：Apple 目录 `142-50020`（BUILD 25G332，18.4 GB）
- 系统更新器 `softwareupdate --fetch-full-installer` 会假成功只生成 29 MB 空壳；
  直接从目录下载 `InstallAssistant.pkg` 再 `installer -pkg` 才可靠
- 空间不足时，把安装器 App 放大到独立 APFS 卷（`disk0s9`），不要动 APFS 容器前部空间
- 原生 Wi-Fi 需要 **MtkWlanNative 0.4.15** + `mtkfe=native mtknativeif=1`
- 26.7.2 上 `MtkWlanNative` 加载后 `system_profiler SPAirPortDataType` 显示
  “Third-Party Wireless Card / MtkWlanNative 0.4.15”，`en1` 为 Wi-Fi 端口
- 26.0 没有原生面板，用归档的 `wifi-menu/` 作为备选前端

## 19. 手动安装 Command Line Tools

`softwareupdate --download "Command Line Tools for Xcode-26.6"` 长时间无进度时，
可以直接从 Apple 软件更新目录取包（产品 `140-17812`）：

```bash
BASE="https://swcdn.apple.com/content/downloads/33/19/140-17812-A_21ZLMMLY4E/zu3xwktttpoe71qiawhzgzvqss6rovawsa"
curl -L -O "$BASE/CLTools_Executables_Universal.pkg"
curl -L -O "$BASE/CLTools_macOS_SDK.pkg"
curl -L -O "$BASE/CLTools_macOSNMOS_SDK.pkg"
curl -L -O "$BASE/CLTools_SwiftBackDeploy.pkg"
sudo installer -pkg CLTools_Executables_Universal.pkg -target /
# 其余三个按同样顺序安装
```

装完 `xcode-select -p` 应指向 `/Library/Developer/CommandLineTools`。

## 20. CPB / EPP 实测无法封顶

在 26.7.2 + Ryzen 9 9955HX 上做负载测试（多核 `yes`）：

| 设置 | 负载下最高频率 |
|---|---|
| EPP = 255（省电） | **5070 MHz** |
| EPP = 128（平衡） | **4777 MHz** |
| CPB off | **5144 MHz** |

原结论：

- EPP 只影响 boost 偏好（`MSR 0xC00102B3 bits[31:24]`），`MaxPerf` 仍停留在 `226`，因此不能封顶
- `CPB off`（`MSR 0xC0010015 bit25`）在这颗 Zen 5 上没有封顶效果

> **2026-12-09 补充更新**：改写 **`MSR_AMD_CPPC_REQ`（`0xC00102B3`）的 `bits[7:0] (MaxPerf)`** 可精确硬封顶单/多核频率（SMU 自动安全配压，无需改 P-State 表），且纯写 **EC `0x37/0x38`** 可硬锁功耗墙。已集成到 **Zfan 2.4.0**，详见 [第 0 节](#0-cpu-功耗与频率限制已突破2026-12-09-更新)。
