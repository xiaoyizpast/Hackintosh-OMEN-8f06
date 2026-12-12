[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Built-in Microphone Driver (AMD ACP6x PDM Array)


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

---

<a id="简体中文"></a>

# 内置麦克风驱动（AMD ACP6x PDM 阵列）


> **原作者与上游项目**：[**Game-5040 / acp6x-pdm-macos**](https://github.com/Game-5040/acp6x-pdm-macos)（v1.0.0 · **MIT License**，详见 [`LICENSE-acp6x-pdm-macos.txt`](LICENSE-acp6x-pdm-macos.txt)）
>
> 感谢 [@Game-5040](https://github.com/Game-5040) 编写并开源这套面向 AMD ACP6x / ACP6.3（Pink Sardine）PDM 数字麦克风阵列的 macOS 驱动，并在 [#1](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/1) 中提供建议。

## 为什么需要本驱动

HP HyperX OMEN PRO 16（主板 `8F06`，Ryzen 9 9955HX）的模拟声卡 `Realtek ALC245` 并未连接内置麦克风；内置双麦 PDM 数字阵列挂载在 AMD Audio CoProcessor **`ACP@0,5`（`pci1022,15e2`，rev `0x62`）** 下。

本驱动分为两层：

| 组件 | 安装位置 | 作用 |
|---|---|---|
| `ACPCapture.kext` | OpenCore ESP `EFI/OC/Kexts/` + `Kernel → Add`（`MinKernel: 25.0.0`） | 惰性挂载 `pci1022,15e2`，配置 ACP6x PDM DMA 环形缓冲并将 48 kHz / 2ch / S32_LE PCM 搬运到内存 |
| `ACPMicPlugin.driver` | `/Library/Audio/Plug-Ins/HAL/` | CoreAudio input-only HAL 插件（含 DC 阻断、高通、AGC 与 Siri 所需的 `'imic'` 数据源控件），暴露为 **`AMD ACP PDM Microphone`** |

## 实测状态（HP OMEN 8F06 · macOS 26.7.3）

- 硬件设备：`pci1022,15e2`，`revision = 0x62 (98)`，BAR0 `256 KB`
- CoreAudio 设备：`AMD ACP PDM Microphone`（2 通道 / 48000 Hz / 默认输入）
- 硬件采集实测：`peak = 0.272`，`rms = 0.128`，真实语音信号正常（不再是 `-65 dBFS` 恒定底噪）
- 支持系统听写、语音备忘录、浏览器、会议软件与 Siri

## 一键安装

```bash
sudo bash mic/install.sh
```

脚本会自动：
1. 识别并挂载本机 EFI 分区（兼容 `NO NAME`、`EFI`、`SYSTEM` 等任意卷标），将完整 `EFI` 备份至桌面
2. 使用防 AppleDouble 方式拷贝 `ACPCapture.kext` 到 `EFI/OC/Kexts/` 并逐文件校验大小
3. 在 `config.plist` 的 `Kernel → Add` 写入启用条目（`MinKernel = 25.0.0`），`plutil -lint` 校验失败自动回滚
4. 将 `ACPMicPlugin.driver` 安装到 `/Library/Audio/Plug-Ins/HAL/` 并重启 `coreaudiod`

安装完成后**重启一次**即可生效。

## 重启后验证

```bash
kmutil showloaded | grep ACPCapture
ioreg -rc ACPCapture -l | grep -E '"(state|revision|barLen|writeBytes|dmaEnable|ticks)"'
system_profiler SPAudioDataType | grep -A5 "AMD ACP PDM"
```

> **提示（NullMoth 驱动环境下的 App 麦克风权限）**：
> 在开启 `amfi=0x80` / `amfi_get_out_of_my_way=0x1` 的 NullMoth 环境下，macOS 不会自动弹出 App 麦克风授权提示，Chrome / 微信 / QQ / Discord 等应用可能因此录到静音。
> 可打开 **1401 → Tools → Microphone and camera → Allow an app...** 为对应应用写入 TCC 麦克风/摄像头权限。

## 卸载

```bash
sudo bash mic/uninstall.sh
```

## 源码与版权

- 上游源码、寄存器文档、DSP 参数调优与探针工具请访问原作者仓库：[https://github.com/Game-5040/acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos)
- 许可证：MIT License · `Copyright (c) 2026 Game-5040`（见 [`LICENSE-acp6x-pdm-macos.txt`](LICENSE-acp6x-pdm-macos.txt)）
