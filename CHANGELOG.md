# 更新日志（CHANGELOG）

## v2.0.0（2026-12-12）— 仓库正式合并 · 全新双端部署体系 · Zfan 3.1.1

### 1. 仓库正式合并与共同维护
- 以保留完整 Git 历史方式（`git merge --allow-unrelated-histories`）正式合并 **[Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)**（MIT），项目由 **@xiaoyizpast** 与 **@Game-5040** 共同维护，完整覆盖 **RTX 5060** 与 **RTX 5070** 两款 HP OMEN 16 (8F06) 机型。
- 合入 Game-5040 完整 22 节实战指南（[`docs/INSTALL-GUIDE-8F06.md`](docs/INSTALL-GUIDE-8F06.md)）、8 篇深度攻关文档（`docs/`）、`snippets/` 与 9 套实用排障工具（`tools/`，并统一清理原个人硬编码路径）。
- 同步收入 Game-5040 三个独立 MIT 子仓源码至 `drivers/`：`s5usbkill-macos`（插 USB 关机断电修复）、`gputemp-macos`（Blackwell GPU 温度 SMC `TG0D/TG0P`）、`continuity-camera-caps`（连续互通相机特效与无线桌上视角垫片）。
- 新增独立归属总表 **[CREDITS.md](CREDITS.md)**，逐项列明全部模块/驱动/工具/文档的实现来源、原作者与许可证。

### 2. 完全从零重构 Windows & macOS 懒人双击图形向导（旧版标记已弃用）
- 新增统一驱动源清单 [`tools/kexts.json`](tools/kexts.json)（Schema v2）与跨平台拉取引擎 [`fetch-kexts.py`](fetch-kexts.py)（支持 `github_release` / `direct_url` / `github_repo_zip` / `local`、`--profile minimal|full` 与 `--mirror` 国内加速）。
- 全新从零打造 **[`installer/windows/`](installer/windows/)**（双击 **`安装与制作EFI（双击运行）.bat`** 启动原生 WinForms 图形向导）：
  - 零命令行、零 Python 依赖；自动体检 8F06 硬件与 U 盘；提供桌面导出 / 直写 U 盘 / 非破坏性写本机 ESP（自动整盘备份，100% 保留 `\EFI\Microsoft`）/ HP 8F06 `bootmgfw` 安全占位 4 种单选模式。
  - 国内镜像优先失败自动切直连 + 内置独立随机 SMBIOS 生成器 + 实时进度条与彩色日志。
- 全新从零打造 **[`installer/macos/`](installer/macos/)**（双击 **`一键部署与系统完善（双击运行）.command`** 启动原生图形完善向导）：
  - 启动即自动运行全系统健康体检，提供「🚀 一键满血全自动完善」「🧩 自由勾选多选安装」「🩺 一键排障修复」「⏪ 从桌面备份一键回滚 EFI」四大懒人模式，自动继承本机原有真实 SMBIOS 并保护多系统引导。
- 旧版 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 正式标记 **已弃用（Deprecated）**。
- 升级 `boards/8F06/EFI/OC/config.plist` 至 26.7.3 黄金基线：`WTLWireless 0.15.5` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + `S5UsbKill` + `GPUTemp` + `ACPCapture` + `ECFanPMIO` + 真实 CPU 名称 (`revpatch=sbvmm,cpuname`) + 移除无用的 `SMCLightSensor.kext` 与易导致闪烁的 `nvfbvrr=1`。

### 3. Zfan 3.1.1 与 240Hz HiDPI 调优
- **Zfan 3.1.1**（`Zfan-3.1.1-macos.dmg`）：新增 `NVRMTelemetry.swift` 免 root 实时读取 RTX 50 GPU 核心/显存频率与 P-State、新增电池模式精确整机功耗（`V × |A|`）、2×2 高密度遥测与 6 项趋势图、修复后台面板收起时 `IODelay` 轮询导致的 21% CPU 占用降至 **0.0%**。
- 新增 **[`tools/display-hidpi/`](tools/display-hidpi/)**：自动探测内屏 EDID 面板 ID 生成 Apple Retina Display Override，解锁 `1440×900`..`2048×1280` @ 240Hz HiDPI，并附带关闭 Dock 放大掉帧与排查 Electron 闪烁指南。

---

## v1.4.1（2026-12-11）
- **Zfan 3.0.1**：新增 NullMoth GPU 满频（`nvmtl-boost`）一键快捷切换与插拔电自动联动，消除 240Hz 下台前调度短动画掉帧。

## v1.4.0（2026-12-10）
- **Zfan 3.0.0**：采用 G-Helper 风格全面重构界面与自定义应用图标，状态栏默认仅显示 CPU 温度，新增全拉条调校、环境自检、日志输出与 `.dmg` 安装包。

## v1.3.0（2026-12-09）
- 整合 `Game-5040/acp6x-pdm-macos`（MIT）解决内置双麦与 Siri；预编译更新 `ECFanPMIO.kext 0.2` 验证 CPPC 频率上限与 EC 功耗墙。

## v1.2.x 及更早
- 跑通 HP HyperX OMEN PRO 16 (8F06) macOS 26.0 / 26.7.2 / 26.7.3、NullMoth Metal 4、MT7925 原生 Wi-Fi、自写 `SSDT-AC`、扬声器 10 段 EQ 与 Zfan 2.x。
