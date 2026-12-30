[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Deep-Dive Technical Documentation Index (`docs/`)

All documents in this directory are **English-first bilingual** (complete English text followed by the verbatim Chinese original).

| Document | Topic | Author |
|---|---|---|
| [`INSTALL-GUIDE-8F06.md`](INSTALL-GUIDE-8F06.md) | Complete 22-section field guide: clean install 15→26, NullMoth 3.4.1, MT7925, dual/triple-boot, Continuity, S5 shutdown, trackpad polling & fan/CPU tuning | @Game-5040 |
| [`INSTALL-PITFALLS-26.md`](INSTALL-PITFALLS-26.md) | macOS 26.7.3 installation, Recovery Wi-Fi, black-screen Setup Assistant, HP ESP menu loop & 9 real-world pitfalls | @xiaoyizpast |
| [`DUALBOOT-TIMEZONE.md`](DUALBOOT-TIMEZONE.md) | Windows + macOS dual-boot 8-hour clock drift & China NTP sync fix | @xiaoyizpast |
| [`DISPLAY-SMOOTHNESS-240HZ.md`](DISPLAY-SMOOTHNESS-240HZ.md) | System animation stutter, true 240Hz HiDPI, Dock/Stage Manager smoothness, RTX 5070 12 GB BAR1 & Electron UI flicker troubleshooting guide | @xiaoyizpast & @Game-5040 |
| [`RTX5070-12GB-BAR1-STATIC-FIX.md`](RTX5070-12GB-BAR1-STATIC-FIX.md) | RTX 5070 Laptop 12 GB slow VRAM paging fix: 16 GB Static BAR1 (13.0× faster VA ops), safe caches (`NVMTL_FC_SPEC=0`, `10.5 → 153.8 fps`) & Antigravity VRAM storm mitigation | @Game-5040 |
| [`TOUCHPAD-146HZ-GPIOPOLL.md`](TOUCHPAD-146HZ-GPIOPOLL.md) | SYNA3533 146 Hz zero-drop trackpad fix (`vi2cgp=1`): AMD GPIO pin 8 level-gated polling + hardware `Scan Time` timestamps | @Game-5040 |
| [`网卡驱动-连续互通.md`](网卡驱动-连续互通.md) | MT7925 wireless driver & Apple Continuity architecture | @Game-5040 |
| [`连续互通-AWDL改动记录.md`](连续互通-AWDL改动记录.md) | AWDL PR #17 integration, patches & build changelog | @Game-5040 |
| [`连续互通攻关全过程-2026-12-05至12-08.md`](连续互通攻关全过程-2026-12-05至12-08.md) | Continuity debugging & bring-up journal (2026-12-05 to 12-08) | @Game-5040 |
| [`airdrop-feasibility.md`](airdrop-feasibility.md) | AirDrop / AWDL technical feasibility analysis | @Game-5040 |
| [`Zfan复用评估.md`](Zfan复用评估.md) | Architecture audit & safety evaluation of `ECFanPMIO.kext` / Zfan | @Game-5040 |
| [`风扇与CPU调度-交付文档.md`](风扇与CPU调度-交付文档.md) | Fan curve & CPU scheduling delivery notes | @Game-5040 |
| [`风扇与CPU调度-实施计划.md`](风扇与CPU调度-实施计划.md) | Fan curve & CPU scheduling implementation plan | @Game-5040 |
| [`风扇与CPU调度-技术要求.md`](风扇与CPU调度-技术要求.md) | Fan curve & CPU scheduling technical requirements | @Game-5040 |

---

<a id="简体中文"></a>

# 深度技术文档索引（`docs/`）

本目录下所有技术档案均已升级为 **英语前置 + 完整中文原文对照** 双语格式。

| 文档 | 主题 | 作者 |
|---|---|---|
| [`INSTALL-GUIDE-8F06.md`](INSTALL-GUIDE-8F06.md) | 22 节完整安装与全硬件攻关长文（macOS 15→26 全新安装、NullMoth 3.4.1、MT7925、双/三系统、连续互通、关机断电、触控板轮询、风扇与功耗） | @Game-5040 |
| [`INSTALL-PITFALLS-26.md`](INSTALL-PITFALLS-26.md) | macOS 26.7.3 装机、Recovery 联网、黑屏设置向导、HP ESP 选单套娃 9 大踩坑全记录 | @xiaoyizpast |
| [`DUALBOOT-TIMEZONE.md`](DUALBOOT-TIMEZONE.md) | Windows + macOS 双系统时间差 8 小时与国内 NTP 对时修复手册 | @xiaoyizpast |
| [`DISPLAY-SMOOTHNESS-240HZ.md`](DISPLAY-SMOOTHNESS-240HZ.md) | 系统动画掉帧、240Hz 真高刷 HiDPI、Dock/台前调度流畅度、RTX 5070 12 GB BAR1 与 Electron 闪烁排障实战指南 | @xiaoyizpast & @Game-5040 |
| [`RTX5070-12GB-BAR1-STATIC-FIX.md`](RTX5070-12GB-BAR1-STATIC-FIX.md) | RTX 5070 Laptop 12 GB 显存分页慢根治方案：16 GB Static BAR1（提速 13.0×）、安全缓存（锁 `NVMTL_FC_SPEC=0`，`10.5 → 153.8 fps`）与 Antigravity 显存风暴治理 | @Game-5040 |
| [`TOUCHPAD-146HZ-GPIOPOLL.md`](TOUCHPAD-146HZ-GPIOPOLL.md) | SYNA3533 触控板 146 Hz 零丢帧修复（`vi2cgp=1`）：AMD GPIO pin 8 电平门控轮询 + 硬件 `Scan Time` 时间戳 | @Game-5040 |
| [`网卡驱动-连续互通.md`](网卡驱动-连续互通.md) | MT7925 网卡驱动与苹果连续互通架构详解 | @Game-5040 |
| [`连续互通-AWDL改动记录.md`](连续互通-AWDL改动记录.md) | AWDL PR #17 集成、补丁与构建改动记录 | @Game-5040 |
| [`连续互通攻关全过程-2026-12-05至12-08.md`](连续互通攻关全过程-2026-12-05至12-08.md) | 连续互通攻关全过程日志（2026-12-05 至 12-08） | @Game-5040 |
| [`airdrop-feasibility.md`](airdrop-feasibility.md) | AirDrop / AWDL 可行性分析报告 | @Game-5040 |
| [`Zfan复用评估.md`](Zfan复用评估.md) | `ECFanPMIO.kext` 与 Zfan 复用评估与安全加固审计 | @Game-5040 |
| [`风扇与CPU调度-交付文档.md`](风扇与CPU调度-交付文档.md) | 风扇曲线与 CPU 调度交付文档 | @Game-5040 |
| [`风扇与CPU调度-实施计划.md`](风扇与CPU调度-实施计划.md) | 风扇曲线与 CPU 调度实施计划 | @Game-5040 |
| [`风扇与CPU调度-技术要求.md`](风扇与CPU调度-技术要求.md) | 风扇曲线与 CPU 调度技术要求 | @Game-5040 |
