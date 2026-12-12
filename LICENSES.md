[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Licenses Overview (LICENSES)

This repository contains **no** proprietary drivers (such as NullMoth NVIDIA drivers) and **no** third-party GPL kext binaries (`boards/8F06/EFI/OC/Kexts/` is intentionally empty). All third-party drivers are fetched directly from their official upstream repositories on the user's machine.

See **[CREDITS.md](CREDITS.md)** for full per-module authorship details.

## 1. Original & Co-Maintained Repository Content (MIT License)

All original configurations, ACPI sources, `installer/` GUI wizards, `zfan/`, `audio/`, `tools/`, `docs/`, `snippets/`, and integrated Game-5040 modules are licensed under the **MIT License** (full text in [`LICENSE`](LICENSE)):

- `Hackintosh-OMEN-8f06` (`Copyright © 2026 xiaoyizpast`)
- `hackintosh-hp-8f06-macos26` (`Copyright © 2026 Game-5040`, copy in [`docs/LICENSE-Game-5040.txt`](docs/LICENSE-Game-5040.txt))
- `mic/` — `Game-5040/acp6x-pdm-macos` (MIT, copy in [`mic/LICENSE-acp6x-pdm-macos.txt`](mic/LICENSE-acp6x-pdm-macos.txt))
- `drivers/s5usbkill-macos/` — `Game-5040/s5usbkill-macos` (MIT)
- `drivers/continuity-camera-caps/` — `Game-5040/continuity-camera-caps` (MIT)
- `drivers/gputemp-macos/` — `Game-5040/gputemp-macos` (MIT; its `vendor/` directory includes Acidanthera Lilu / VirtualSMC SDK headers under BSD-3-Clause, copies in `drivers/gputemp-macos/vendor/LICENSE-*.txt`)

## 2. Upstream Third-Party Projects (Fetched Directly at Deploy Time)

| Project | License | URL |
|---|---|---|
| OpenCorePkg | BSD-3-Clause | https://github.com/acidanthera/OpenCorePkg/blob/master/LICENSE.txt |
| Lilu / VirtualSMC / WhateverGreen / BrightnessKeys / NVMeFix / RestrictEvents | BSD-3-Clause | https://github.com/acidanthera |
| AMFIPass | BSD-3-Clause | https://github.com/dortania/OpenCore-Legacy-Patcher |
| ECEnabler | BSD-3-Clause | https://github.com/1Revenger1/ECEnabler |
| USBToolBox | BSD-3-Clause | https://github.com/USBToolBox/kext |
| WTLWireless | ISC | https://github.com/watchthelight-labs/WTLWireless |
| BtRpaFix / LegionBtFix / BtLeDlFix / SidecarFix-NV | MIT / Upstream | https://github.com/KSLengYu |
| **VoodooI2C** | **GPL-3.0** | https://github.com/VoodooI2C/VoodooI2C/blob/master/LICENSE |
| **VoodooPS2** | **GPL-2.0** | https://github.com/acidanthera/VoodooPS2/blob/master/LICENSE.txt |
| **BrcmPatchRAM (`BlueToolFixup`)** | **GPL-2.0** | https://github.com/acidanthera/BrcmPatchRAM/blob/master/LICENSE |
| **RealtekRTL8111** | **GPL-2.0** | https://github.com/Mieze/RTL8111_driver_for_OS_X |
| NullMoth NVIDIA driver & 1401 | See upstream | https://github.com/nullmoth/nvidia-macos-driver |

> **GPL Compliance Note**: Redistributing binaries of GPL-2.0/GPL-3.0 kexts requires accompanying source or a written offer. This repository avoids redistributing any GPL binaries by automating direct downloads from each upstream repository via `tools/kexts.json` and `fetch-kexts.py`.

---

<a id="简体中文"></a>

# 许可证说明（LICENSES）

本仓库**不包含**任何闭源驱动（如 NullMoth NVIDIA 驱动）或第三方 GPL 内核扩展二进制文件（`boards/8F06/EFI/OC/Kexts/` 为空）。所有第三方驱动均由用户运行安装向导时直接从对应上游官方仓库获取。

各模块的详细归属与作者关系，请同时参阅 **[CREDITS.md](CREDITS.md)**。

## 一、本仓库原创与联合合并内容（MIT License）

本仓库所有原创配置文件、ACPI 源码、`installer/` 懒人图形向导、`zfan/`、`audio/`、`tools/`、`docs/`、`snippets/` 以及合入的以下 Game-5040 自研模块均采用 **MIT License**（完整文本见根目录 [`LICENSE`](LICENSE)）：

- `Hackintosh-OMEN-8f06`（Copyright © 2026 **xiaoyizpast**）
- `hackintosh-hp-8f06-macos26`（Copyright © 2026 **Game-5040**，副本见 [`docs/LICENSE-Game-5040.txt`](docs/LICENSE-Game-5040.txt)）
- `mic/` — `Game-5040/acp6x-pdm-macos`（MIT，副本见 [`mic/LICENSE-acp6x-pdm-macos.txt`](mic/LICENSE-acp6x-pdm-macos.txt)）
- `drivers/s5usbkill-macos/` — `Game-5040/s5usbkill-macos`（MIT，见目录内 `LICENSE`）
- `drivers/continuity-camera-caps/` — `Game-5040/continuity-camera-caps`（MIT，见目录内 `LICENSE`）
- `drivers/gputemp-macos/` — `Game-5040/gputemp-macos`（MIT；其 `vendor/` 目录引用 Acidanthera Lilu / VirtualSMC SDK 头文件，遵循 BSD-3-Clause，许可副本见 `drivers/gputemp-macos/vendor/LICENSE-*.txt`）

## 二、上游第三方项目许可（由脚本在用户本机直接拉取）

| 项目 | 许可证 | 链接 |
|---|---|---|
| OpenCorePkg | BSD-3-Clause | https://github.com/acidanthera/OpenCorePkg/blob/master/LICENSE.txt |
| Lilu / VirtualSMC / WhateverGreen / BrightnessKeys / NVMeFix / RestrictEvents | BSD-3-Clause | https://github.com/acidanthera |
| AMFIPass | BSD-3-Clause | https://github.com/dortania/OpenCore-Legacy-Patcher |
| ECEnabler | BSD-3-Clause | https://github.com/1Revenger1/ECEnabler |
| USBToolBox | BSD-3-Clause | https://github.com/USBToolBox/kext |
| WTLWireless | ISC | https://github.com/watchthelight-labs/WTLWireless |
| BtRpaFix / LegionBtFix / BtLeDlFix / SidecarFix-NV | MIT / 见上游 | https://github.com/KSLengYu |
| **VoodooI2C** | **GPL-3.0** | https://github.com/VoodooI2C/VoodooI2C/blob/master/LICENSE |
| **VoodooPS2** | **GPL-2.0** | https://github.com/acidanthera/VoodooPS2/blob/master/LICENSE.txt |
| **BrcmPatchRAM（BlueToolFixup）** | **GPL-2.0** | https://github.com/acidanthera/BrcmPatchRAM/blob/master/LICENSE |
| **RealtekRTL8111** | **GPL-2.0** | https://github.com/Mieze/RTL8111_driver_for_OS_X |
| NullMoth NVIDIA driver & 1401 | 见上游仓库 | https://github.com/nullmoth/nvidia-macos-driver |

> **GPL 合规说明**：VoodooI2C（GPL-3.0）、BrcmPatchRAM / VoodooPS2 / RealtekRTL8111（GPL-2.0）若以二进制形式再分发须同时附带对应源码或书面要约。本仓库通过 `tools/kexts.json` 与 `fetch-kexts.py` 自动化引导用户从各官方上游直接下载，不向仓库提交任何 GPL 二进制文件。
