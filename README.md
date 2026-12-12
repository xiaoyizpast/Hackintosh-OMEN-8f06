# HP OMEN 16（主板 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070）· macOS 26 Tahoe

> **联合维护项目**：本仓库现已正式合并 **[@xiaoyizpast/Hackintosh-OMEN-8f06](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06)** 与 **[@Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)**（完整保留双方 Git 提交历史与 MIT 许可），并由 **@xiaoyizpast** 与 **@Game-5040** 共同维护。
>
> **不是通用 EFI**，专用于 **HP OMEN 16 / HyperX OMEN PRO 16（主板 ID `8F06`，子系统 `103c:8f06`）**。其他机型请勿直接套用。

[English](README.en.md) · **简体中文** · [🪄 Windows/macOS 双击懒人安装向导](installer/README.md) · [🧾 各模块方案归属表单](CREDITS.md) · [📘 22 节完整实战与踩坑长文](docs/INSTALL-GUIDE-8F06.md) · [🌀 Zfan 3.1.1 控制中心](zfan/README.md)

---

## 核心环境与双机型验证

| 项目 | 实测配置（双维护者机型均已跑通） |
|---|---|
| 机型 / 主板 | **HP HyperX OMEN PRO 16 / HP OMEN 16-ap1xxx**（主板 `8F06`，`pci103c,8f06`） |
| 处理器 | AMD Ryzen 9 9955HX（16 核 32 线程，Zen 5 Fire Range；关于本机已显示真实名称） |
| 独立显卡 | **NVIDIA GeForce RTX 5060 Laptop (0x2D19)** & **RTX 5070 Laptop (0x2D18)** · NullMoth **3.4.1** (Metal 4，MUX 设为独显直连) |
| 内置屏幕 | 16" `2560×1600 @ 240Hz` eDP（完整解锁 `1440×900`..`2048×1280` 240Hz Retina HiDPI） |
| 无线 / 蓝牙 | MediaTek MT7925（PCI `14C3:7925` / USB `0E8D:8C38`）· `WTLWireless 0.15.5` + 连续互通蓝牙栈 |
| 声卡 / 麦克风 | Realtek ALC245（`NMXAudio` + 可选 10 段 EQ）+ AMD ACP6x PDM 内置双麦阵列（支持 Siri） |
| 系统 / 引导 | **macOS 26.7.3 Tahoe (25G342)** / Darwin 25.6.0 · OpenCore **1.0.9** · SMBIOS `MacBookPro16,2` |

> ⚠️ **使用前请务必阅读 [DISCLAIMER.md](DISCLAIMER.md) 与 [LICENSES.md](LICENSES.md)**。本仓库不含任何闭源 NVIDIA 驱动或 GPL 驱动二进制（`boards/8F06/EFI/OC/Kexts/` 为空），所有第三方驱动均由部署脚本在你的机器上从上游官方 Release 实时拉取。
>
> 💬 **QQ 交流群**：`1109117425`（问题反馈、EFI 交流）

---

## 一、完整硬件与功能支持矩阵（v2.0.0）

> 每一项实现方案的具体原创作者与上游出处，请见独立表单 **[CREDITS.md](CREDITS.md)**。

| 功能模块 | 状态 | 实现方案 | 主要来源 |
|---|---|---|---|
| **引导与多系统** | ✅ | OpenCore 1.0.9，支持 Windows 双系统（含 HP 固件 `bootmgfw` 安全占位模式）与 Ubuntu 三系统 | @xiaoyizpast & @Game-5040 |
| **显卡 Metal 4** | ✅ | NullMoth NVIDIA 驱动 **3.4.1**（通过 [1401](https://github.com/nullmoth/1401) 安装，保持默认干净 `nvrm610.conf`） | NullMoth |
| **内屏 240Hz + HiDPI** | ✅ | Apple Retina Display Override（`tools/display-hidpi/`）+ `nvfbhidpi=1 nvfbdsr=1`（解锁 1440×900..2048×1280 @ 240Hz；移除 `nvfbvrr=1` 根治 Electron 闪烁） | @xiaoyizpast |
| **硬件背光 + 重启记忆** | ✅ | `nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon | @Game-5040 / Acidanthera |
| **Wi-Fi (MT7925)** | ✅ | `WTLWireless 0.15.5` 原生 macOS 菜单前端（`mtkfe=native mtknativeif=1`），含 5 GHz 热点支持 | watchthelight-labs |
| **蓝牙 & 连续互通全家桶** | ✅ | `WTLWirelessBt` + `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + AWDL（PR #17）：**AirDrop 双向（30–45 MB/s）、通用控制、Apple Watch 解锁、有线/无线 Sidecar（无线 50–58 fps）、连续互通相机特效与无线桌上视角** | KSLengYu / @Game-5040 / @xiaoyizpast |
| **内置双麦阵列 & Siri** | ✅ | `ACPCapture.kext` (ACP6x PDM DMA) + `ACPMicPlugin.driver`（含 `'imic'` 控件支持 Siri） | @Game-5040 (`acp6x-pdm-macos`) |
| **扬声器输出 & EQ** | ✅ | `NMXAudio` 原生输出 + 可选 BlackHole 2ch + CamillaDSP 10 段系统级均衡器 (`audio/`) | @xiaoyizpast / NullMoth |
| **风扇 / 限频 / 功耗墙 / 遥测** | ✅ | **Zfan 3.1.1** + `ECFanPMIO.kext`（G-Helper 风格面板、CPPC 频率上限、EC `0x37/0x38` 功耗墙、NVRM 免 root 实时 RTX 50 频率/P-State、电池整机功耗、`nvmtl-boost` 电源联动、后台 0.0% 空闲 CPU） | @xiaoyizpast |
| **GPU 温度 (SMC)** | ✅ | `GPUTemp.kext` 直读 Blackwell THERM `0xAD0A90..A4`，发布标准 SMC `TG0D`/`TG0P` | @Game-5040 (`gputemp-macos`) |
| **关机断电（插 USB 不重启）** | ✅ | `S5UsbKill.kext`（挂入 IOKit PM 树 `systemWillShutdown` 清 xHCI PME 并置 D3hot） | @Game-5040 (`s5usbkill-macos`) |
| **电池与交流电状态** | ✅ | `ECEnabler` + `SMCBatteryManager` + 8F06 专用 `SSDT-AC.aml`（读 EC `0x40` bit0） | @xiaoyizpast |
| **真实 CPU 名称** | ✅ | `RestrictEvents` + `revpatch=sbvmm,cpuname` + `revcpu=1` + `ProcessorType=3841` | Acidanthera / @xiaoyizpast |
| **触控板 / 键盘 / 有线网 / 摄像头** | ✅ | `VoodooI2C`（`-vi2c-force-polling`）+ `VoodooPS2` + `RealtekRTL8111` + 原生 UVC | Acidanthera / VoodooI2C / Mieze |
| **合盖外屏模式** | ✅ | `tools/clamshell/` 守护（外接屏合盖禁休眠并自动熄内屏背光） | @xiaoyizpast |
| **S3 睡眠** | ❌ | 主板固件仅声明 Modern Standby (S0ix)，无硬件 S3 | 硬件固件限制 |
| **AMD 核显 / 混合输出** | ❌ | 已 `disable-gpu` 屏蔽；BIOS 请切为 **Discrete (独显直连)** 模式 | 硬件 / 驱动限制 |
| **H.264 硬解** | ❌ | NullMoth 3.4.1 支持 HEVC 硬解，暂不支持 H.264 硬解 | NullMoth 驱动限制 |

---

## 二、全新双击懒人部署方式（Windows & macOS 全图形化向导）

v2.0.0 **彻底从零重构了 Windows 与 macOS 双端安装及完善程序**（原 `tools/windows/get-efi.ps1` 与 `tools/macos/get-efi.sh` 已正式标记 **已弃用**），全程图形化、零命令行、国内镜像自动容错、绝不破坏 Windows/Ubuntu 引导。详细说明见 **[installer/README.md](installer/README.md)**。

### 方式 A：Windows 端（双击图形向导，零 Python / 零命令行）

下载并解压本仓库后，直接双击运行：

👉 **`installer\windows\安装与制作EFI（双击运行）.bat`**

打开原生图形界面向导后，点一下鼠标即可完成：
- **自动检测硬件**（确认 HP 8F06 主板、CPU 与显卡）与插上的 U 盘
- **四种傻瓜模式单选**：桌面生成完整 EFI（最安全默认）/ 直写 U 盘 / 非破坏性写入本机 ESP（自动整盘备份，100% 保留 `\EFI\Microsoft`）/ HP 8F06 `bootmgfw` 安全兼容模式
- **国内加速线路自动容错** + **自动生成本机独立随机 SMBIOS 序列号**（告别手动 GenSMBIOS）

### 方式 B：macOS 端（双击图形完善向导，自动体检 + 一键满血 + 秒回滚）

进入 macOS 26.7.3 并通过 [NullMoth 1401](https://github.com/nullmoth/1401) 安装 NVIDIA **3.4.1** 显卡驱动后，在访达（Finder）中直接双击：

👉 **`installer/macos/一键部署与系统完善（双击运行）.command`**

打开即自动运行全系统健康体检，并弹出原生图形选择菜单：
- 🚀 **一键满血全自动完善（最推荐小白）**：自动整盘备份原 ESP 到桌面 → 无损升级最新 26.7.3 EFI（**自动继承你的真实 SMBIOS 序列号**，完整保留 Windows/Ubuntu）→ 一键装齐内置双麦、Zfan 3.1.1、240Hz Retina HiDPI、硬件背光记忆、连续互通相机特效垫片 → 自动清理闪烁/掉帧雷区
- 🧩 **自由勾选安装**：原生多选列表按需安装任意模块（含可选扬声器 10 段 EQ）
- 🩺 **一键排障修复**：自动修蓝牙 NVRAM、清理 `nvrm610.conf` 实验参数、关闭 Dock 放大掉帧、刷新音频
- ⏪ **一键从桌面备份回滚 EFI**：自动列出桌面备份包，随时秒退回

> 极客/自动化同样支持终端调用 `bash installer/macos/omen-8f06-assistant.sh --check` / `--auto` 或 `./fetch-kexts.sh`；**Zfan 3.1.1** 独立图形安装包 `Zfan-3.1.1-macos.dmg` 可从 [Releases](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/releases) 直接下载。

---

## 三、仓库目录总览

```text
Hackintosh-OMEN-8f06/
├── installer/                   # 【全新重构】Windows & macOS 双击懒人图形向导 (v2.0.0)
│   ├── windows/                 #   双击「安装与制作EFI（双击运行）.bat」启动原生 WinForms 向导
│   └── macos/                   #   双击「一键部署与系统完善（双击运行）.command」启动原生图形向导
├── boards/8F06/                 # HP 8F06 OpenCore 1.0.9 EFI 模板、ACPI 与 SSDT-AC 源码
├── zfan/                        # Zfan 3.1.1（G-Helper 风格 SwiftUI + ECFanPMIO.kext + DMG 打包）
├── mic/                         # 内置麦克风驱动（Game-5040/acp6x-pdm-macos，MIT）
├── audio/                       # 扬声器 10 段系统级 EQ（BlackHole + CamillaDSP）
├── drivers/                     # 合入的独立 MIT 驱动源码仓（均保留原 LICENSE）
│   ├── s5usbkill-macos/         #   插 USB 关机变重启修复（S5UsbKill.kext）
│   ├── gputemp-macos/           #   RTX 50 Blackwell GPU 温度 SMC（GPUTemp.kext）
│   └── continuity-camera-caps/  #   连续互通相机特效 & 无线桌上视角垫片
├── tools/                       # 实用工具集
│   ├── display-hidpi/           #   【新】240Hz 真高刷 + Retina HiDPI Display Override 安装器
│   ├── brightness/              #   硬件背光重启记忆 LaunchDaemon
│   ├── s5usb/                   #   USB 关机断电诊断与编译工具
│   ├── clamshell/               #   合盖外屏防休眠与熄内屏守护
│   ├── boot-verbose/            #   开机跑码 (-v) 一键开关
│   ├── oc-debug/                #   OpenCore DEBUG / RELEASE 切换
│   ├── oc-fixes/                #   VoodooI2C 轮询参数修复脚本
│   ├── oc-picker-tidy/          #   OpenCore 启动菜单整理
│   ├── vi2c-patch/              #   触控板 HID 匹配诊断修复
│   ├── hidpi/                   #   显示模式底层枚举工具 (modes.c)
│   ├── wifi/                    #   MT7925 命令行连接与热点排障脚本
│   └── kexts.json               #   全平台单一驱动清单
├── docs/                        # 深度实战与攻关文档库
│   ├── INSTALL-GUIDE-8F06.md    #   22 节全新安装与全硬件攻关完整实战指南（@Game-5040）
│   ├── 网卡驱动-连续互通.md       #   MT7925 网卡与连续互通架构说明
│   ├── 连续互通-AWDL改动记录.md   #   AWDL PR #17 集成与补丁记录
│   ├── 连续互通攻关全过程-2026-12-05至12-08.md
│   ├── airdrop-feasibility.md   #   AirDrop 可行性分析
│   ├── Zfan复用评估.md           #   ECFanPMIO 与 Zfan 架构审计报告
│   └── 风扇与CPU调度-*.md        #   温控/功耗墙交付与技术规范
├── snippets/                    # OpenCore config.plist 关键配置片段参考
├── wifi-menu/                   # 非原生前端备选菜单栏 Wi-Fi App
├── CREDITS.md                   # 【单独表单】项目各部分实现方案来源与作者归属总表
├── STATUS.md                    # 当前状态与待办路线图
├── DRIVERS.md                   # 驱动详情与加载顺序说明
├── PITFALLS-2.md                # 关键技术突破与踩坑补充记录
├── LICENSES.md                  # 开源许可证总览
└── DISCLAIMER.md                # 免责声明
```

---

## 四、关键避坑速查（必看）

1. **为什么不要跨大版本从 macOS 15 原地升级到 26？**
   - 本机实测系统更新升级到 26 会卡死，正确做法是保留原卷、**新建 APFS 卷全新安装 26.7.3**，详细操作见 [`docs/INSTALL-GUIDE-8F06.md`](docs/INSTALL-GUIDE-8F06.md) 第一节。
2. **240Hz 掉帧 / Electron 应用（VS Code / Antigravity）闪烁 / Blender 启动闪退？**
   - 保持 `/Library/GPUBundles/nvmtl/nvrm610.conf` 为 NullMoth 3.4.1 **默认干净配置**，**不要开启实验性 `NVMTL_TILE_SHADING=1`**（会导致 Blender 空指针闪退及 Electron 闪烁）和同步锁帧项。
   - **不要在 `boot-args` 中开启 `nvfbvrr=1`**（内屏 VRR 易与 WindowServer / Chromium 合成器冲突）；保留 `nvfbhidpi=1 nvfbdsr=1` 锁死固定 240Hz，再运行 `sudo bash tools/display-hidpi/install.sh` 即可丝滑稳定。
   - 台前调度短动画掉帧可启用 NullMoth `nvmtl-boost`（Zfan 3.0.1+ 已集成一键切换与插拔电自动联动）。
3. **接 USB 设备点关机后立刻自动重启？**
   - macOS 在 8F06 上不会调用 ACPI `_PTS`，纯 SSDT 路线无效；v2.0.0 默认已集成 `S5UsbKill.kext`（IOKit PM 树 `systemWillShutdown` 钩子），彻底根治。
4. **蓝牙不工作或 `Address: NULL`？**
   - 必须保证加载顺序为 `WTLWireless` → `WTLWirelessNative` → `WTLWirelessBt` → `BlueToolFixup` → `LegionBtFix` → `BtLeDlFix` → `BtRpaFix`，且 NVRAM 中 `bluetoothInternalControllerInfo` **必须精确为 14 字节零值**（v2.0.0 `config.plist` 已配好）。
5. **第三方 App（浏览器/会议软件）录内置麦克风无声？**
   - macOS 26 需授予 TCC 麦克风权限：打开 `1401` → `Tools` → `Microphone and camera` 授权，并在「系统设置 → 声音 → 输入」选择内置麦克风。
6. **卡 `EB|LOG:EXITBS:START`？**
   - 本机 AM5 平台 `DevirtualiseMmio` 与 `SetupVirtualMap` **必须保持 `true`**，不要按通用验证器提示改成 `false`。

---

## 五、致谢与协作

本项目由 **[@xiaoyizpast](https://github.com/xiaoyizpast)** 与 **[@Game-5040](https://github.com/Game-5040)** 共同维护，完整实现归属与上游开源致谢请查阅 **[CREDITS.md](CREDITS.md)**。欢迎同款 8F06 机主提交实测反馈与 Pull Request！
