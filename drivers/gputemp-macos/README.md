[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# GPUTemp — NVIDIA Blackwell laptop GPU temperature on macOS


> Don't want to build it? Grab `GPUTemp-1.0.0.zip` from
> [Releases](https://github.com/Game-5040/gputemp-macos/releases) — it contains the built kext,
> README and LICENSE.

Gives macOS a working GPU temperature reading for NVIDIA RTX 50-series (Blackwell)
laptop GPUs.

| | |
|---|---|
| Platform | macOS 13–26 (verified on 26.7.3 / Darwin 25.6.0, x86_64) |
| GPU | GB202 / GB206 (tested: RTX 5070 Laptop 12 GB, `10de:2d18`) |
| Requires | VirtualSMC (SMC key publication), OpenCore 1.0.8+ |
| Output | IORegistry properties + SMC keys `TG0D` (edge) / `TG0P` (hotspot) |
| Kind | read-only (no GPU register writes) |

## The problem

NullMoth's `NVAccel.kext` reads temperature from `BAR0 + 0x20460` only:

```
000000000001413b  movl  0x20460(%rax), %r14d
0000000000014145  shrl  $0x8, %r15d
0000000000014150  andl  $0x1ff, %r15d          ; (raw >> 8) & 0x1FF, valid 1..125
```

That offset is correct on Ampere, but on Blackwell it returns `0xBADF1100`
(decodes to 273 °C), so the driver refuses to publish anything.

## The registers

Blackwell exposes six temperature DWORDs in the THERM block:

| Register | Offset | Meaning |
|---|---|---|
| S1–S4 | `0xAD0A90` / `94` / `98` / `9C` | per-die sensors |
| S5 | `0xAD0AA0` | max of the four (hotspot) |
| S6 | `0xAD0AA4` | edge reference (used for display) |

Format is **Q8.8**: low 16 bits = °C × 256; when valid the high 16 bits are `0x4000`.

```
raw = 0x40003920
temp = (raw & 0xFFFF) / 256 = 0x3920 / 256 = 57.125 °C
```

Sources: EVGA `blackwell-sensors.c` (`die_temp_offset[]`), CoolerControl
(`REGISTER_OFFSET_HOTSPOT=0x00ad0aa0`, `TEMP_SCALE_FACTOR=256`), igor'sLAB notes on
S1–S6 and the `0x4000` header. On the test machine all six registers carry the header
(`HeaderMask = 0x3F`).

### Side note for upstream

Changing `NVAccel`'s offset from `0x20460` to `0xAD0A90` is enough: its existing
decode `(raw >> 8) & 0x1FF` already yields `0x39 = 57 °C`. Upstream only needs a
per-chip offset, no new driver — this kext is the interim solution and also exposes
hotspot (S5).

## Measurements

RTX 5070 Laptop (NVK GB206-A), 20 s Metal compute load (3298 dispatches):

| Moment | `TG0D` (edge) | `TG0P` (hotspot) |
|---|---|---|
| idle | 59.15 °C | 61.46 °C |
| load 5 s | 68.43 | 73.25 |
| load 10 s | 69.96 | 74.96 |
| load 15 s | 70.46 | 75.75 |
| load 20 s | **71.62** | **76.90** |
| 8 s after load | 62.84 | 65.00 |

## Build

Requires [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK) (kernel headers
plus the `c_start`/`c_stop` libkmod trampolines). Xcode 26 dropped `kextsymboltool`
and `libcc_kext.a`, so the system SDK cannot replace it.

```bash
git clone --depth 1 https://github.com/acidanthera/MacKernelSDK.git
export MKS="$PWD/MacKernelSDK"

./build.sh                       # produces GPUTemp.kext
./tools/build.sh                 # optional: smcread + GPUTempBar.app
```

## Install

```bash
sudo ./install.sh install        # backs up config, copies kext, adds Kernel→Add entry
sudo reboot
./install.sh status
```

`install.sh` refuses to run unless `VirtualSMC.kext` is present on the ESP and enabled
in `Kernel→Add`. It also repairs a dirty ESP automatically.

## Where to see the temperature

```bash
open tools/GPUTempBar.app        # menu bar: 58/61° (edge/hotspot), refresh 2 s
tools/temp.sh -w                 # terminal, live
tools/smcread TG0D TG0P
ioreg -rc GPUTemp -w0 | grep -E "TempS5|TempS6"    # 0.01 °C units
```

## Rollback

```bash
sudo ./install.sh rollback
sudo reboot
```

## Limitations

- Readings can go stale while the GPU sits in D3 (`nvrtd3=1`); the driver retries
  every second and recovers once the GPU powers up.
- Blackwell only. Ampere's `0x20460` already works; Ada untested.
- x86_64 Hackintosh only.
- Does not populate `NVAccel`'s `PerformanceStatistics["Temperature(C)"]`.

## License

MIT — see [LICENSE](LICENSE). Headers under `vendor/` come from Lilu and VirtualSMC
(BSD-3-Clause); original texts are kept in `vendor/LICENSE-*.txt`.

---

<a id="简体中文"></a>

# GPUTemp —— macOS 下的 NVIDIA Blackwell 笔记本 GPU 温度


> 不想自己编译？到 [Releases](https://github.com/Game-5040/gputemp-macos/releases) 下载
> `GPUTemp-1.0.0.zip`，里面是编译好的 kext、README 与 LICENSE。

让 macOS 读到 NVIDIA RTX 50 系（Blackwell）笔记本 GPU 的温度。

| 项目 | 说明 |
|---|---|
| 平台 | macOS 13–26（本机验证：26.7.3 / Darwin 25.6.0，x86_64） |
| 显卡 | GB202 / GB206（本机：RTX 5070 Laptop 12 GB，`10de:2d18`） |
| 依赖 | VirtualSMC（SMC 键发布）、OpenCore 1.0.8+ |
| 输出 | IORegistry 属性 + SMC 键 `TG0D`（edge）/ `TG0P`（hotspot） |
| 类型 | 只读（不写 GPU 寄存器） |

## 问题

NullMoth 驱动的 `NVAccel.kext` 只从 `BAR0 + 0x20460` 读温度：

```
000000000001413b  movl  0x20460(%rax), %r14d
0000000000014145  shrl  $0x8, %r15d
0000000000014150  andl  $0x1ff, %r15d          ; (raw >> 8) & 0x1FF，有效 1..125
```

这个偏移在 Ampere 上是对的，在 Blackwell 上返回哨兵值 `0xBADF1100`（解码 273），
驱动于是拒绝发布温度 —— 系统里就没有 GPU 温度。

## 方案

Blackwell 的温度寄存器在 **THERM 块**，六个 DWORD：

| 寄存器 | 偏移 | 含义 |
|---|---|---|
| S1–S4 | `0xAD0A90` / `94` / `98` / `9C` | 各 die 传感器 |
| S5 | `0xAD0AA0` | 四者最大值（hotspot） |
| S6 | `0xAD0AA4` | edge 参考值（标准显示用） |

格式 **Q8.8**：低 16 位 = 温度 × 256；有效时高 16 位 = `0x4000`；范围 0–130 °C。

```
raw = 0x40003920
温度 = (raw & 0xFFFF) / 256 = 0x3920 / 256 = 57.125 °C
```

依据：EVGA `blackwell-sensors.c` 的 `die_temp_offset[]`、CoolerControl 的
`REGISTER_OFFSET_HOTSPOT=0x00ad0aa0` + `TEMP_SCALE_FACTOR=256`、igor'sLAB 对 S1–S6
与 `0x4000` 头的说明；本机实测六个寄存器全部带 `0x4000` 头（`HeaderMask = 0x3F`）。

### 与 NVAccel 的关系

顺带一个发现：把 NVAccel 的**偏移**从 `0x20460` 换成 `0xAD0A90`，它现有的解码
`(raw >> 8) & 0x1FF` 直接就能算出 `0x39 = 57 °C` —— 也就是说上游其实只需要按芯片
选偏移，不必新写驱动。本驱动是在上游修好之前的可用方案，并且额外提供了 hotspot（S5）。

## 实测

本机 RTX 5070 Laptop（NVK GB206-A），Metal 计算负载 20 秒（3298 次 dispatch）：

| 时刻 | `TG0D`（edge） | `TG0P`（hotspot） |
|---|---|---|
| 空载 | 59.15 °C | 61.46 °C |
| 负载 5 s | 68.43 | 73.25 |
| 负载 10 s | 69.96 | 74.96 |
| 负载 15 s | 70.46 | 75.75 |
| 负载 20 s | **71.62** | **76.90** |
| 停载 8 s | 62.84 | 65.00 |

两个关键性质都成立：温度随 GPU 负载上升 12.5 / 15.4 °C；hotspot 始终高于 edge
2.3–5.3 °C。停载后 8 秒回落约 9 °C（实时读数，无滤波滞后）。

## 构建

依赖 [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK)（内核头文件 + libkmod
的 `c_start`/`c_stop` 蹦床）。Xcode 26 已经移除了 `kextsymboltool` 和 `libcc_kext.a`，
系统 SDK 无法替代这一步。

```bash
git clone --depth 1 https://github.com/acidanthera/MacKernelSDK.git
export MKS="$PWD/MacKernelSDK"     # 或把 MacKernelSDK 放到本目录下

./build.sh                          # 产出 GPUTemp.kext
```

`build.sh` 会自检 `_kmod_info` 与 `__start` 是否存在 —— 少了 `__start`，kext 能加载
但类不会注册，白重启一次。

可选工具（命令行读数 + 菜单栏显示）：

```bash
./tools/build.sh                    # 产出 tools/smcread 与 tools/GPUTempBar.app
```

## 安装

需要 OpenCore 的 ESP 与 VirtualSMC：

```bash
sudo ./install.sh install           # 备份 config、复制 kext、加 Kernel→Add 条目
sudo reboot
```

`install.sh` 会先确认 ESP 上存在 `VirtualSMC.kext` 且已在 `Kernel→Add` 里启用，
否则直接拒绝（依赖缺失时 kext 不会加载）。ESP 挂载失败会自动 `repairVolume`。

安装后验证：

```bash
./install.sh status                 # 加载状态 + 驱动属性 + SMC 键
```

四项判据：

1. `kmutil showloaded` 出现 `org.shang.driver.GPUTemp`；
2. `ioreg -rc GPUTemp` 里 `HeaderMask = 0x3F`，`TempS6` 是合理温度；
3. `tools/smcread TG0D TG0P` 能读出 `sp78` 值；
4. 跑负载时数值跟着变。

## 在哪看温度

**菜单栏**（最方便）：

```bash
open tools/GPUTempBar.app            # 右上角出现 58/61°
```

左边 edge、右边 hotspot，每 2 秒刷新，悬停显示完整数值。开机自启：系统设置 →
通用 → 登录项 → 加上这个 app。

**命令行**：

```bash
tools/temp.sh          # 一次
tools/temp.sh -w       # 每 2 秒刷新
tools/smcread TG0D TG0P
ioreg -rc GPUTemp -w0 | grep -E "TempS5|TempS6"     # 单位 0.01 °C
```

**第三方 App**：iStat Menus / Stats / Hot 这类工具能否显示取决于它们内置的 SMC 键表；
`TG0D`/`TG0P` 是标准键名，多数会认。如果不显示，用上面的菜单栏工具。

## 回滚

```bash
sudo ./install.sh rollback          # 删 Kernel→Add 条目，kext 改名保留
sudo reboot
```

## 已知限制

- **GPU 处于 D3（空闲深度睡眠）时读数可能失效**：如果开了 `nvrtd3=1`，睡眠后读到的
  可能是 `0xFFFFFFFF`；驱动每秒重试，GPU 上电后自动恢复，期间温度停在旧值。
- **只覆盖 Blackwell**（GB20x）。Ampere 的 `0x20460` 本来就能用，不需要本驱动；
  Ada 未验证。
- **只支持 x86_64** 的 Hackintosh（`Arch = x86_64`）。
- **不替代 NVAccel**：`NVAccel` 的 `PerformanceStatistics["Temperature(C)"]` 仍然没有，
  本驱动走的是独立属性 + SMC 键。

## 许可

MIT，见 [LICENSE](LICENSE)。`vendor/` 下的头文件来自 Lilu 与 VirtualSMC，按
BSD-3-Clause 授权，原始文本保留在 `vendor/LICENSE-*.txt`。
