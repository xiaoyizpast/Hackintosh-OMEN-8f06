# Zfan — Fan, Frequency & Power Limit Control for HP HyperX OMEN PRO 16 (8F06)

[简体中文](README.md)

**Fan control + AMD CPPC frequency capping + pure-EC CPU power limits are now implemented in source (Zfan 2.4.0 / `ECFanPMIO` 0.2).**

> ⚠️ **Build required on macOS**: The prebuilt `zfan/kext/ECFanPMIO.kext` binary in this repo is still `0.1` (fan control & read-only telemetry only). Run **`bash zfan/build.sh`** on macOS to compile `ECFanPMIO.kext` 0.2 and `Zfan.app` 2.4.0, then run `sudo bash zfan/setup.sh` and reboot.

| Item | Value |
|---|---|
| Model | HP HyperX OMEN PRO 16 (board `103c:8f06`) |
| OS | macOS 12+ (verified on macOS 26.x) |
| Fan control | EC manual mode `0x62=0x0E`, target `0x34/0x35` (100 RPM units, 5000 RPM hard cap) |
| **CPU power limit** | **Pure EC `0x37` (`OSPL`) / `0x38` (`OSPT`)** (1 W units, clamped `15–85 W` or `0xFE` unlimited; no WMI/SMI) |
| **CPU frequency cap** | **All-core `MSR_AMD_CPPC_REQ` (`0xC00102B3`)** (`min=37`, `max=37–226`, `epp=0–255`; SMU handles safe V/F) |
| Telemetry | EC `0xB0–0xB3` / `0x57` / `0xB7`, RAPL (`0xC0010299/B`), APERF-MPERF (`0xE7/E8`) |
| Author | xiaoyizpast · MIT |

## Features (2.4.0)

- One-click power/frequency presets calibrated on Ryzen 9 9955HX (`Freq MHz ≈ MaxPerf × 28.65` across `45–155`, < 0.5% error):
  - `eco`: `25 W` + CPPC `37:76:255` (~2.19 GHz)
  - `office` (recommended): `35 W` + CPPC `37:115:192` (~3.30 GHz)
  - `balanced`: `45 W` + CPPC `37:135:128` (~3.87 GHz)
  - `full`: `55 W` + CPPC `37:226:0` (stock default)
- Independent CPPC `MaxPerf` and EC `0x37/0x38` power limit selectors
- Fan presets (Quiet 45% / Balanced 65% / Beast 100% / Auto) & 4-point manual temperature curve
- Battery auto power save (`25 W` + CPPC `37:76:255`, debounced and auto-restored on AC)
- Pre-login LaunchDaemon (`zfan-boot.sh`) restoring fan, CPPC, EPP, and EC power limit
- `IOLock` EC mutex & double-read stability check filtering occasional `0x90` dirty bytes
- Graceful fallback to `EPP`-only mode when running with the older `0.1` kext

## Build & Setup (macOS)

```bash
bash zfan/build.sh
sudo bash zfan/setup.sh
```

Reboot once, then verify:

```bash
sysctl kern.cppc kern.ecpl kern.ecfan
fan profile office
```

## CLI

```bash
fan status / 70 / max / auto
fan profile [eco|office|balanced|full]
fan power   [status|15-85|ospl:ospt|default|unlimited]
fan cppc    [status|eco|office|balanced|full|reset|max=N|mhz=M|min=N|epp=N|min:max:epp]
amd-epp status / value 255 / cpb off
```

## Safety

- The kext never touches the EC or writes MSRs at boot; writes only happen on explicit `sysctl` / app requests
- Never modifies voltage or P-State tables (`0xC0010064`); CPPC verifies `AuthenticAMD` + `CPUID 0x80000008 EBX[27]` and clamps values to `CPPC_CAP1`
- To recover from unexpected EC state, run `fan auto`, `fan power default`, or fully power-cycle the laptop
- Hardware behavior was validated on Windows via PawnIO (with `HPOmenCap` stopped); verify macOS kext loading via `sysctl kern.cppc kern.ecpl` and `kern.cpupower` (see [PITFALLS-2.md](../PITFALLS-2.md))

## License

MIT · xiaoyizpast
