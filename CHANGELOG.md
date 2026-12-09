## v1.3.0（2026-12-09）

### 新增

- **内置麦克风驱动整合（解决 [#1](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/1)）**：整合 [@Game-5040](https://github.com/Game-5040) 开源的 [**acp6x-pdm-macos**](https://github.com/Game-5040/acp6x-pdm-macos) v1.0.0（MIT License，版权归原作者 Game-5040）：
  - 新增 [`mic/`](mic/README.md) 目录：`ACPCapture.kext`、`ACPMicPlugin.driver`、一键安装/卸载脚本 `install.sh` / `uninstall.sh` 与原始 MIT 许可 `LICENSE-acp6x-pdm-macos.txt`
  - `boards/8F06/EFI/OC/config.plist` 新增 `ACPCapture.kext`（`MinKernel: 25.0.0`）并默认开启 `MaxBIOSVersion=true`
  - `fetch-kexts.py` 与 `tools/kexts.json` 加入 `Game-5040/acp6x-pdm-macos`
  - 本机 HP OMEN 8F06 · macOS 26.7.3 (25G342) 实测通过：`AMD ACP PDM Microphone`（2ch / 48 kHz / 支持 Siri），硬件采集实测 `peak=0.272 / rms=0.128`
- **Zfan 2.4.0 / `ECFanPMIO.kext 0.2` 完成 macOS 26.7.3 真机编译与验证**：
  - 仓库内 `zfan/kext/ECFanPMIO.kext` 更新为 macOS 实机编译并通过 `_kmod_info` 校验的 **0.2** 版本
  - 实测：`kern.ecfan`、`kern.cpufreq (4129 MHz)`、`kern.cpupower (37.3 W)`、`kern.cppc (en=1 min=37 max=135 epp=128)`、`kern.ecpl (ospl=45 ospt=45)` 全部生效

### 修复

- `zfan/build.sh`：为 `swiftc` 补全 `-sdk "$SDK"` 参数并按 SDK 实际情况检测 `-lkmod`
- `zfan/setup.sh` / `tools/macos/get-efi.sh`：自动识别 ESP 实际挂载点（兼容 `NO NAME` / `EFI` / `SYSTEM` 等卷标），修正 `sudo` 下 LaunchAgent UID、FAT32 AppleDouble 复制与 `get-efi.sh` 缺少 `import os` / 支持 `26.7.*`
- `tools/clamshell/`：修复硬编码路径 `/Users/macos/bin` → `/usr/local/bin`
- 更新 `README.md`、`README.en.md`、`STATUS.md`、`DRIVERS.md`、`LICENSES.md` 为 macOS 26.7.3 / NullMoth 3.4.1 / WTLWireless 0.15.5 实测状态

## 2026-12-09

- zfan: 2.4.0 / `ECFanPMIO` 0.2（源码更新，需在 macOS 下运行 `bash zfan/build.sh` 重新编译）
  - 新增 AMD CPPC 频率上限控制（`kern.cppc` / `kern.cppc_set`）：CPUID 校验 `AuthenticAMD` + `X86_FEATURE_CPPC` 后经 `mp_rendezvous_no_intrs` 全核同步写 `MSR 0xC00102B3`，9955HX 线性标定 `Freq ≈ MaxPerf × 28.65 MHz`
  - 新增纯 EC CPU 功耗墙控制（`kern.ecpl` / `kern.ecpl_set`）：直接读写 EC `0x37 (OSPL)` / `0x38 (OSPT)`（`15–85W` 或 `0xFE` 不限，停用 `HPOmenCap` 实测 25W 稳锁 `25.0 ± 0.1W`，无需 WMI/SMI）
  - `ECFanPMIO.cpp` 加入 `IOLock` EC 并发互斥锁与双读一致性校验，修正 `kern.ecwrite` 白名单加入 `0x37/0x38/0x39`
  - `Zfan.app` 性能页新增 4 套一键预设（`25W/35W/45W/55W`）、CPPC 与 EC 功耗墙下拉、电池自动省电防抖与 AC 自动恢复
  - `fan` CLI 新增 `power` / `cppc` / `profile` 子命令；`zfan-boot.sh` 支持登录前恢复 CPPC 与 EC 功耗墙
  - 新增 `zfan/build.sh` 一键编译 `.kext` 与 `Zfan.app`；`setup.sh` 优先从 `zfan/Zfan.app` 安装
- docs: 更新 `PITFALLS-2.md`、`README.md`、`zfan/README.md`、`zfan/README.en.md`（附 `DSDT GM29` 逆向与实测标定表）

## 2026-11-22

- audio: 新增 BlackHole + CamillaDSP 系统级 EQ（Small Speakers 曲线，近似 DTS/Realtek 调音）
- audio: 新增安装/卸载脚本、LaunchAgent、默认输出切换
- zfan: 2.3.1 修复冷启动配置恢复、LaunchAgent 路径、开机守护、风扇 5000 RPM 上限、睡眠切 auto

# 更新日志

## v1.2.6（2026-11-11）

### 新增

- README 中英文新增「26.7.2 升级记录」与「驱动补全清单」
- macOS 获取脚本：26.7.1/26.7.2 自动安装 `MtkWlanNative.kext` 并追加 `mtkfe=native mtknativeif=1`
- `tools/kexts.json` 加入 `MtkWlanNative.kext`
- `zfan/kext` 更新为修复 sysctl 浮点的 `ECFanPMIO.kext`

### 修复

- `kern.cpufreq` / `kern.cpupower` 返回 `f`（内核 printf 不支持 `%f`）

## v1.2.5（2026-11-10）

### 新增

- 26.7.2（25G332）升级验证：NullMoth 2.8.1、Metal 4、ALC245、MtkWlanNative 0.4.15
- 原生 Wi-Fi：MtkWlanNative + `mtkfe=native mtknativeif=1`
- 屏蔽固件更新：`MaxBIOSVersion=true`
- CPU 频率/功耗：修复内核 `%f` 问题，`kern.cpufreq` / `kern.cpupower` 正常
- `PITFALLS-2.md` 新增第 16–19 节

### 修复

- `ECFanPMIO.kext` sysctl 浮点格式化
- 26.0 的 WiFi Menu 归档为备选方案

## v1.2.3（2026-11-10）

### 新增

- **Zfan 风扇控制（已支持）**：`zfan/`
  - `zfan/README.md`：功能、安装、数据来源、安全说明
  - `zfan/setup.sh`：一键补全运行环境（写 kext、装 App/CLI、自启、校验）
  - `zfan/kext/`：`ECFanPMIO.kext` 及源码
  - `zfan/bin/`：`fan`、`amd-epp`
  - `zfan/src/main.swift`：App 源码
- 根 `README.md` 顶部加入 **Zfan：风扇控制（已支持）** 段落

### 更新

- `PITFALLS-2.md`：说明风扇控制由 Zfan 提供
- Release 附件同时包含 EFI 包与 Zfan 安装包

## v1.2.1（2026-11-10）

- `tools/windows/get-efi.ps1` 改为 **PowerShell 7**（`#requires -version 7.0`）
  - 提权重启时复用当前宿主（`pwsh`），不再固定调用 `powershell.exe`
  - 去掉 PowerShell 7 中已废弃的 `-UseBasicParsing`
  - 硬件检查只保留主板 **8F06** 与 CPU **9955HX**，**不再检查显卡**

## v1.2.0（2026-11-10）

### 新增

- `tools/windows/get-efi.ps1`：Windows 侧最小 EFI 构建
  - 硬件检查（8F06 / 9955HX / RTX 5060）
  - 下载最新 release、补最小 kext（Lilu、VirtualSMC、WhateverGreen、NVMeFix、USBToolBox）
  - 挂载 ESP、备份现有 EFI、写入、调整 UEFI 启动项
  - 每一步都有确认框，失败自动打开预填 issue
  - 完成后弹出 README 指引
- `tools/macos/get-efi.sh`：macOS 侧补全
  - 下载最新 release、备份并写入 EFI
  - 按 `tools/kexts.json` 补全全部驱动（含 MtkWlan / MtkBt）
  - 写入已验证的 boot-args 与蓝牙 NVRAM 键
  - 每步确认，失败自动开 issue
  - 明确警告可能无法开机、需具备救援能力
- `tools/kexts.json`：驱动清单（仓库 → kext 名）
- `tools/README.md`：两份脚本的使用顺序与风险

### 更新

- `PITFALLS-2.md`：新增「CPU 功耗与频率限制不可调整」结论
- `README.md`：顶部加入该结论链接与脚本入口

## v1.1.0（2026-11-10）

文档与验证更新，不含风扇控制。

### 新增

- `PITFALLS-2.md`：v1 之后的新踩坑与文件获取方式
  - 内存容量在 AMD 平台显示不一致（`hw.physmem` / `hw.usermem` 不可信）
  - CPU 实时频率无系统接口，只能 APG 或 APERF/MPERF
  - CPU 功耗可用 RAPL 读取
  - GPU 功耗/频率驱动不暴露
  - 功耗墙在 BIOS WMI，macOS 内核求值 ACPI 会死锁
  - 修改 P-State 表无效且会导致死机
  - EPP 可调但不封顶，只有关 CPB 能锁基频
  - Windows 驱动被 HVCI 拦截，改用 PawnIO / HWiNFO / UXTU
- `CHANGELOG.md`（本文件）

### 更新

- `README.md`
  - Wi-Fi 接口说明改为按实际网卡数量命名（本机为 `en1`，非固定 `en2`）
  - 补充 26.0 无原生 Wi-Fi 面板的说明与上游 issue 链接
  - 链接 `PITFALLS-2.md`
- `STATUS.md`
  - Wi-Fi 状态改为「以太网前端 `en1` 联网正常；26.0 无原生 Wi-Fi 面板」

### 验证

- `kmutil showloaded`：`org.watchthelight.MtkWlan 0.12.1`、`org.watchthelight.MtkBt 0.2.4`
- `en1`：`182.151.161.216/22`，默认路由，`ping 1.1.1.1` 平均 76 ms
- 上游记录：[WTLMtkWireless#6](https://github.com/watchthelight-labs/WTLMtkWireless/issues/6)

### 说明

本版本不包含风扇控制相关内容；风扇/功耗调优不在本仓库范围内。
