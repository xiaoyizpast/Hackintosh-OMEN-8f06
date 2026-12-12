> **Bilingual (English + 简体中文) main document**: [`README.md`](README.md)

[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Zfan 3.2.0 — Fan, Frequency Cap, Power Limit, GPU Boost & Telemetry Control for HP OMEN 16 (8F06)

**Complete G-Helper-style SwiftUI control center + `ECFanPMIO.kext` (0.2) for HP OMEN 16 (`103c:8f06`, Ryzen 9 9955HX + auto-detected RTX 5060 / 5070 / 5070 Ti / 5080 / 5090 Laptop).**

| Item | Specification |
|---|---|
| Model | HP HyperX OMEN PRO 16 / HP OMEN 16-ap1xxx (board `103c:8f06`) |
| OS | macOS 13+ (verified on macOS `26.7.3 / 25G342`) |
| Fan Control | EC manual mode `0x62=0x0E`, targets `0x34/0x35` (100 RPM units, 5000 RPM hard cap), 4-point custom curve |
| **CPU Power Limit** | **Pure EC `0x37` (`OSPL`) / `0x38` (`OSPT`)** (`15–85 W` or `0xFE` unlimited; zero WMI/SMI) |
| **CPU Frequency Cap** | **All-core AMD `MSR_AMD_CPPC_REQ` (`0xC00102B3`)** (`MinPerf=37`, `MaxPerf=37–231`, `EPP=0–255`; safe SMU V/F) |
| **GPU Telemetry (Rootless)** | Direct `NVRM` UserClient (`0x20801037` / `0x20802068`) reading real-time **RTX 50 Core (GPC MHz), Memory (MCLK MHz) & P-State (P0–P8)** |
| **System Power** | Real-time CPU RAPL (`0xC0010299/B`) + exact **Battery Total System Power (`V × |A|`)** via `AppleSmartBattery` |
| **GPU Boost Auto-Switch** | Built-in quick toggle & AC/Battery auto-switch for NullMoth `nvmtl-boost` (fixes 240Hz Stage Manager animation drops) |
| Author & License | `@xiaoyizpast` · MIT License |

## Highlights (3.0.0 → 3.2.0)

- **3.2.0 (2026-12-12)**: Automatic NVIDIA Blackwell Laptop GPU detection (**RTX 5060 / 5070 / 5070 Ti / 5080 / 5090**, PCI ID + `nvrm-gpu-profile` + real VRAM total), GPU-tier-aware dual-sensor fan curve for 140W/175W GPUs, `GPUTemp.kext` IORegistry fallback when EC returns 0, and dedicated GPU self-check item.
- **3.1.1 (2026-12-12)**: Reduced background idle CPU usage from ~21% down to **0.0%** by skipping slow kernel `IODelay` MSR (`kern.cpufreq` / `kern.cpupower`) and NVRM telemetry polls whenever the popover panel is closed.
- **3.1.0 (2026-12-11)**:
  - Added `NVRMTelemetry.swift` — rootless live **RTX 50 GPU Core/Memory clocks & P-State** directly from NullMoth `NVRM`.
  - Upgraded to 2×2 high-density telemetry cards + 6 live sparklines (CPU Temp, GPU Temp, CPU Freq, GPU Core Freq, Total/CPU Power, Fan RPM) and exact battery total system power (`V × |A|`).
- **3.0.1 (2026-12-11)**: Added NullMoth **`nvmtl-boost` quick toggle** & AC/Battery automatic switching (passwordless scoped helper `/usr/local/bin/zfan-gpuboost`).
- **3.0.0 (2026-12-10)**: Complete G-Helper-style SwiftUI redesign with custom app icon, CPU-temp-only default menu bar display, continuous sliders for CPPC / EC Power Limit / EPP / Fan, pin-to-float window, Environment Self-Check drawer, file logging (`~/Library/Logs/Zfan/zfan.log`), and `.dmg` packaging.

## Quick Install

Download **`Zfan-3.2.0-macos.dmg`** from [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases), or build & install from source:

```bash
bash zfan/build.sh --dmg
sudo bash zfan/setup.sh
```

Reboot once and verify:

```bash
sysctl kern.cppc kern.ecpl kern.ecfan
fan profile office
```

## CLI Quick Reference

```bash
fan status / 70 / max / auto
fan profile [eco|office|balanced|full]
fan power   [status|15-85|ospl:ospt|default|unlimited]
fan cppc    [status|eco|office|balanced|full|reset|max=N|mhz=M|min=N|epp=N|min:max:epp]
amd-epp status / value 255 / cpb off
```

## Safety

- `ECFanPMIO.kext` never touches EC or MSRs at boot; writes occur only on explicit `sysctl` / app requests.
- Never modifies voltage or P-State tables (`0xC0010064`); validates `AuthenticAMD` + `CPUID 0x80000008 EBX[27]` and clamps values to `CPPC_CAP1`.
- To reset any state: run `fan auto`, `fan power default`, or power-cycle the laptop.
