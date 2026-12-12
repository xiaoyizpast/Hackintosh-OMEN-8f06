> **Bilingual (English + 简体中文) main document**: [`README.md`](README.md)

# Built-in Microphone Driver (AMD ACP6x PDM Array)

[简体中文](README.md) · **English**

> **Original Author & Upstream Project**: [**Game-5040 / acp6x-pdm-macos**](https://github.com/Game-5040/acp6x-pdm-macos) (v1.0.0 · **MIT License**, see [`LICENSE-acp6x-pdm-macos.txt`](LICENSE-acp6x-pdm-macos.txt))
>
> Special thanks to [@Game-5040](https://github.com/Game-5040) for authoring and open-sourcing this macOS driver for AMD ACP6x / ACP6.3 PDM digital microphone arrays and sharing it in [#1](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/1).

## Overview

On the HP HyperX OMEN PRO 16 (board `8F06`, Ryzen 9 9955HX), the internal microphones are a PDM digital array wired to the AMD Audio CoProcessor (**`pci1022,15e2`**, rev `0x62`), not to the Realtek ALC245 analog codec.

- **`ACPCapture.kext`**: minimal PCI kext injected via OpenCore (`MinKernel: 25.0.0`), configures the ACP6x PDM DMA ring buffer lazily on user-space demand.
- **`ACPMicPlugin.driver`**: CoreAudio input-only HAL plugin installed to `/Library/Audio/Plug-Ins/HAL/`, exposing **`AMD ACP PDM Microphone`** (48 kHz / 2ch) with DC blocking, high-pass filtering, AGC, and the `'imic'` data source control required by Siri.

## Verified on OMEN 8F06 (macOS 26.7.3)

- PCI device: `pci1022,15e2`, rev `0x62` (98), BAR0 `256 KB`
- CoreAudio input: `AMD ACP PDM Microphone` (2ch / 48 kHz)
- Hardware capture verified with real signal (`peak = 0.272`, `rms = 0.128`)

## Install / Uninstall

```bash
# Install (backs up EFI, copies kext with per-file verification, updates config.plist, installs HAL plugin)
sudo bash mic/install.sh

# Reboot once, then verify:
kmutil showloaded | grep ACPCapture
system_profiler SPAudioDataType | grep -A5 "AMD ACP PDM"

# Uninstall
sudo bash mic/uninstall.sh
```

> **Note for NullMoth users**: With `amfi=0x80` / `amfi_get_out_of_my_way=0x1`, macOS does not show microphone permission prompts for apps such as Chrome, WeChat, QQ, or Discord. Use **1401 → Tools → Microphone and camera → Allow an app...** to grant TCC permissions.

## License & Credits

- Upstream source, register notes, and DSP tuning: [https://github.com/Game-5040/acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos)
- MIT License — `Copyright (c) 2026 Game-5040` ([`LICENSE-acp6x-pdm-macos.txt`](LICENSE-acp6x-pdm-macos.txt))
