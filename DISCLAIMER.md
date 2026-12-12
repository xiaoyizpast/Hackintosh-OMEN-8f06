[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Disclaimer

## 1. Sources of Content

All configurations, SSDTs, scripts, and documentation in this repository come from **public open-source projects and community resources** combined with **on-device debugging and original work by the co-maintainers** (`@xiaoyizpast` & `@Game-5040`).

- All third-party drivers remain the copyright and property of their respective authors (see [CREDITS.md](CREDITS.md) and [DRIVERS.md](DRIVERS.md)).
- No guarantee is made regarding accuracy, completeness, or fitness for your hardware.
- Configurations reflect tested results on HP OMEN 16 (Board `8F06`); different models or BIOS versions may behave completely differently.

## 2. Hardware Risk Warning (Important)

> **Warning based on community reports (not independently verified by the maintainers):**
>
> Some users have reported a **potential risk of physical GPU damage** on systems running the NullMoth NVIDIA driver, mostly involving RTX 30/40/50-series GPUs, suspected to relate to GPU Firmware (GSP) takeover. Treat this experimental open-source driver with caution. The maintainers accept no responsibility for any personal or hardware loss.

Additional notes:
- This repository does **not** contain or redistribute any NullMoth NVIDIA driver files.
- Evaluate the risk yourself and check the official NullMoth repository and issues before installing.

## 3. Limitation of Liability

To the maximum extent permitted by applicable law:
- Any **direct or indirect loss** arising from using this repository (including data loss, unbootable systems, hardware damage, voided warranties, or lost time) is **borne solely by the user**.
- Everything is provided **"AS IS"** without warranty of any kind, express or implied.

## 4. Respect & Acknowledgements

**Deepest respect to the NullMoth team** for bringing Metal acceleration to RTX 30/40/50-series GPUs on macOS with no commercial reward, as well as Acidanthera, watchthelight-labs, KSLengYu, VoodooI2C, 1Revenger1, and the entire open-source Hackintosh community.

---

<a id="简体中文"></a>

# 免责声明

## 一、内容来源

本仓库的所有配置、SSDT、脚本与文档，均来自**互联网公开资料**（各驱动作者的项目主页、社区教程、论坛讨论）以及**共同维护者（`@xiaoyizpast` & `@Game-5040`）的原创开发、整理与实机调试**。

- 所有第三方驱动的版权与著作权归各自作者所有，链接见 [CREDITS.md](CREDITS.md) 与 [DRIVERS.md](DRIVERS.md)
- 维护者**不保证**内容的准确性、完整性或适用于你的硬件
- 仓库中的配置基于 HP OMEN 16（主板 `8F06`）实测结果，换机型或换 BIOS 版本可能完全不同

## 二、硬件风险警告（重要）

> **以下为警示内容，来自社区报告，维护者未做独立验证：**
>
> 有社区用户报告，在运行 NullMoth NVIDIA 显卡驱动的设备上存在一定概率从硬件上物理损坏显卡，报告集中在 30–50 系产品，初步推测与 GPU Firmware（GSP）接管相关。请谨慎评估并关注上游仓库最新动态，维护者不对任何个人或硬件损失负责。

补充说明：
- 本仓库**不包含** NullMoth 驱动的任何文件，也不会替你分发它
- NullMoth 属于逆向/实验性质驱动，请务必自行评估风险

## 三、责任限制

在适用法律允许的最大范围内：
- 使用本仓库内容造成的任何**直接或间接损失**（包括但不限于：数据丢失、系统无法启动、硬件损坏、保修失效、时间损失），**由使用者自行承担**
- 不提供任何明示或暗示的担保；若不同意以上条款，请勿使用本仓库内容

## 四、致谢与敬意

**对 NullMoth 团队致以最崇高的敬意**，同时感谢 OpenCore、Lilu、VirtualSMC、WhateverGreen、VoodooI2C、WTLWireless、KSLengYu 等所有开源项目作者。
