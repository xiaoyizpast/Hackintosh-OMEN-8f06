> **Bilingual (English + 简体中文) main document**: [`README.md`](README.md)

# HP OMEN 16 (Board 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070) · macOS 26 Tahoe

> **Co-maintained Repository**: This project is the official merger of **[@xiaoyizpast/Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06)** and **[@Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)** (with full Git history and MIT licensing preserved), co-maintained by **@xiaoyizpast** and **@Game-5040**.
>
> **Not a generic EFI** — tailored specifically for **HP OMEN 16 / HyperX OMEN PRO 16 (Board `8F06`, Subsystem `103c:8f06`)**.

**English** · [简体中文](README.md) · [🪄 Turnkey GUI Installers](installer/README.md) · [🧾 Attribution Matrix (CREDITS)](CREDITS.md) · [📘 Full 22-Section Install Guide (ZH)](docs/INSTALL-GUIDE-8F06.md) · [🌀 Zfan 3.2.0](zfan/README.md)

---

## Verified Hardware & Software Baseline

| Component | Verified Specification (RTX 5060 & RTX 5070 both tested) |
|---|---|
| Model / Board | **HP HyperX OMEN PRO 16 / HP OMEN 16-ap1xxx** (Board `8F06`, `pci103c,8f06`) |
| CPU | AMD Ryzen 9 9955HX (16C/32T, Zen 5 Fire Range; real CPU name enabled in About This Mac) |
| GPU | **NVIDIA GeForce RTX 5060 Laptop (0x2D19)** & **RTX 5070 Laptop (0x2D18)** · NullMoth **3.4.1** (Metal 4, Discrete MUX) |
| Built-in Display | 16" `2560×1600 @ 240Hz` eDP (full 16:10 Retina HiDPI ladder `1440×900`..`2048×1280` @ 240Hz) |
| Wi-Fi / BT | MediaTek MT7925 (`14C3:7925` / `0E8D:8C38`) · `WTLWireless 0.15.5` + Continuity BLE stack |
| Audio / Mic | Realtek ALC245 (`NMXAudio` + optional 10-band CamillaDSP EQ) + AMD ACP6x PDM dual mic array (Siri supported) |
| OS / Bootloader | **macOS 26.7.3 Tahoe (25G342)** / Darwin 25.6.0 · OpenCore **1.0.9** · SMBIOS `MacBookPro16,2` |

> ⚠️ Please read **[DISCLAIMER.md](DISCLAIMER.md)** and **[LICENSES.md](LICENSES.md)** before use. No proprietary NVIDIA binaries or GPL kexts are redistributed in `boards/8F06/EFI/OC/Kexts/`; all upstream drivers are fetched directly on your machine from their official releases.

---

## Feature Support Matrix (v2.0.0)

Full per-component authorship and upstream links are documented in **[CREDITS.md](CREDITS.md)**.

| Feature | Status | Solution | Primary Credit |
|---|---|---|---|
| Bootloader & Multi-boot | ✅ | OpenCore 1.0.9 (Windows dual-boot incl. HP `bootmgfw` safe shim + Ubuntu triple-boot) | @xiaoyizpast & @Game-5040 |
| Metal 4 GPU Acceleration | ✅ | NullMoth NVIDIA **3.4.1** (installed via `1401`; keep clean stock `nvrm610.conf` or verified safe caches via `tools/hidpi/tune-nvrm-conf.sh`) | NullMoth |
| Internal 240Hz + Retina HiDPI & 12 GB BAR1 Fix | ✅ | Display Override (`tools/display-hidpi/`) + `nvfbhidpi=1 nvfbdsr=1` (no `nvfbvrr=1`); **RTX 5070 12 GB**: 16 GB Static BAR1 (`tools/hidpi/test-bar1-16g.sh`, **13.0× faster VA ops**) + safe caches (`NVMTL_FC_SPEC=0`, **`10.5 → 153.8 fps`**) + Antigravity anti-VRAM-storm launcher ([docs](docs/RTX5070-12GB-BAR1-STATIC-FIX.md)) | @xiaoyizpast & @Game-5040 |
| Hardware Backlight & Persistence | ✅ | `nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon | @Game-5040 / Acidanthera |
| Wi-Fi & Continuity Suite | ✅ | `WTLWireless 0.15.5` + `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + clean upstream AWDL (PR #17 `awdl-full-test`): **AirDrop, Universal Control, Apple Watch Unlock, Wired/Wireless Sidecar (60 fps hardware NVENC HEVC 420 + `sidecar-fit-macos` Full Screen/Sidebar/Touch Bar recovery), Continuity Camera effects & wireless Desk View (`continuity-camera-caps` v1.1 allowlisted)** | KSLengYu / watchthelight-labs / @Game-5040 |
| Built-in Dual Mic & Siri | ✅ | `ACPCapture.kext` + `ACPMicPlugin.driver` (`'imic'` data source for Siri) | @Game-5040 (`acp6x-pdm-macos`) |
| Fan, Frequency Cap, Power Limit & Telemetry | ✅ | **Zfan 3.2.0** + `ECFanPMIO.kext` (G-Helper UI, auto-detects RTX 5060–5090, CPPC `MSR 0xC00102B3`, EC `0x37/0x38` PL, rootless NVRM RTX 50 clocks/P-State, battery total power, `nvmtl-boost` AC/battery auto-switch, 0.0% idle CPU) | @xiaoyizpast |
| GPU Temperature (SMC) | ✅ | `GPUTemp.kext` reading Blackwell THERM `0xAD0A90..A4` → SMC `TG0D`/`TG0P` | @Game-5040 (`gputemp-macos`) |
| Shutdown with USB Attached | ✅ | `S5UsbKill.kext` (IOKit PM tree `systemWillShutdown` hook clearing xHCI PME + D3hot) | @Game-5040 (`s5usbkill-macos`) |
| Battery & AC Adapter Status | ✅ | `ECEnabler` + `SMCBatteryManager` + custom 8F06 `SSDT-AC.aml` (EC `0x40` bit0) | @xiaoyizpast |
| Trackpad / Keyboard / Ethernet | ✅ | `VoodooI2C` (`-vi2c-force-polling`) + optional [`voodooi2chid-amd-gpiopoll`](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll) (`vi2cgp=1`, **146.3 Hz / 0% drops**, [docs](docs/TOUCHPAD-146HZ-GPIOPOLL.md)) + `VoodooPS2` + `RealtekRTL8111` | VoodooI2C / @Game-5040 / Acidanthera / Mieze |
| S3 Sleep / AMD iGPU / H.264 HW Decode | ❌ | Firmware has Modern Standby only (no S3); iGPU disabled (`Discrete` MUX); HEVC HW decode works, H.264 unsupported in NullMoth 3.4.1 | Hardware / Upstream limitation |

---

## Quick Turnkey Deployment (Rebuilt from Scratch for v2.0.0)

> Legacy scripts (`tools/windows/get-efi.ps1` and `tools/macos/get-efi.sh`) are now officially **Deprecated**.

### Windows — Double-Click Native GUI Wizard (Zero CLI)

Extract the repository and double-click:
- **`installer\windows\安装与制作EFI（双击运行）.bat`**

Includes automatic 8F06 hardware & USB drive detection, smart mirror fallback, random `MacBookPro16,2` SMBIOS generation, non-destructive ESP update (preserving `\EFI\Microsoft`), and HP `bootmgfw` safe shim mode.

### macOS — Double-Click Guided Assistant (Health Check + One-Click Full Setup + Instant Rollback)

After installing NullMoth NVIDIA **3.4.1** via `1401`, double-click in Finder:
- **`installer/macos/一键部署与系统完善（双击运行）.command`**

Runs an automatic system health check and lets you choose via native macOS dialogs:
- **One-Click Full Setup**: auto-backups ESP, upgrades EFI while inheriting your real SMBIOS & keeping Windows/Ubuntu, installs Mic + Zfan 3.2.0 + 240Hz HiDPI + Brightness persistence + Continuity Camera caps, and clears flicker pitfalls.
- **Custom Multi-Select**, **One-Click Troubleshooting**, or **One-Click Rollback** from Desktop backups.

See **[installer/README.md](installer/README.md)** for full details and **[CREDITS.md](CREDITS.md)** for full authorship attribution.
