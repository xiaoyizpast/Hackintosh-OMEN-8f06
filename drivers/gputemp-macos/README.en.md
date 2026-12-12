> **Bilingual (English + 简体中文) main document**: [`README.md`](README.md)

# GPUTemp — NVIDIA Blackwell laptop GPU temperature on macOS

**English | [简体中文](README.md)**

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
