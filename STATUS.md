# HP OMEN 16 (8F06) 当前进展与路线图（v2.0.0）

- **最新验证系统**：macOS **26.7.3 Tahoe（25G342）** / Darwin 25.6.0
- **引导器**：OpenCore **1.0.9**
- **显卡驱动**：NullMoth NVIDIA **3.4.1**（Metal 4）
- **实测覆盖显卡**：RTX 5060 Laptop（`@xiaoyizpast`）与 RTX 5070 Laptop（`@Game-5040`）

## 已完成并双机验证

- [x] **引导与多系统**：OpenCore 1.0.9、Windows 双系统（含 HP 8F06 `bootmgfw` 安全占位）、Ubuntu 三系统（`OpenLinuxBoot` + `Ext4Dxe`）
- [x] **显示与高刷**：NullMoth 3.4.1 Metal 4 + 内屏 2560×1600@240Hz 真高刷 + Apple Retina HiDPI（`1440×900`..`2048×1280`@240Hz）+ 消除 Dock/台前调度掉帧与 Electron 闪烁
- [x] **硬件背光 + 重启记忆**：`nvrmacpibl=1` + `BrightnessKeys` + `tools/brightness/` LaunchDaemon
- [x] **网络与连续互通全家桶**：`WTLWireless 0.15.5` + AWDL（PR #17）+ `BlueToolFixup` + `LegionBtFix` + `BtLeDlFix` + `BtRpaFix` + `continuity-camera-caps`
  - AirDrop 双向（30–45 MB/s）、通用控制、Apple Watch 解锁、有线/无线 Sidecar（无线 50–58 fps）、连续互通相机特效与无线桌上视角、iPhone 5 GHz 热点
- [x] **内置双麦与 Siri**：`ACPCapture.kext` + `ACPMicPlugin.driver`（`@Game-5040/acp6x-pdm-macos`）
- [x] **扬声器输出与系统级 EQ**：`NMXAudio` + 可选 BlackHole 2ch + CamillaDSP 10 段均衡器
- [x] **散热、频率上限、功耗墙与实时遥测**：**Zfan 3.1.1** + `ECFanPMIO.kext`（CPPC `MSR 0xC00102B3`、EC `0x37/0x38`、NVRM 免 root GPU 频率/P-State、电池整机功耗、`nvmtl-boost` 自动联动、0.0% 后台空闲 CPU）
- [x] **GPU 温度 SMC**：`GPUTemp.kext`（Blackwell THERM → `TG0D`/`TG0P`）
- [x] **接 USB 关机断电**：`S5UsbKill.kext`（IOKit PM 树 `systemWillShutdown` 钩子）
- [x] **电池与 AC 状态**：`ECEnabler` + `SMCBatteryManager` + `SSDT-AC.aml`
- [x] **真实 CPU 名称**：关于本机显示 `AMD Ryzen 9 9955HX`
- [x] **双端重构懒人图形向导**：全新 `installer/windows/安装与制作EFI（双击运行）.bat`（原生 WinForms GUI）、`installer/macos/一键部署与系统完善（双击运行）.command`（原生弹窗体检/一键满血/回滚）与单一清单 `tools/kexts.json`（旧版 `tools/*/get-efi.*` 已正式弃用）

## 后续优化方向

- [ ] `ECFanPMIO.kext` 增强：引入 30 秒心跳看门狗、`systemWillShutdown` 自动归还 EC 风扇与 CPPC 复位、`ec_read_stable` 脏读过滤（采纳 `docs/Zfan复用评估.md` 审计建议）
- [ ] 跟进上游 `WTLWireless` PR #17 正式合入主线，使 `fetch-kexts.py` 无需手动编译即可直接获得完整 AWDL 二进制
- [ ] 跟进 NullMoth 后续版本对 H.264 硬解与系统默认玻璃图标渲染残影的修复

## 硬件或架构级不可解项

- **S3 睡眠**：HP 8F06 主板固件仅声明 Modern Standby (S0ix)，无硬件 S3 状态。
- **AMD 9955HX 核显 / 混合显卡输出**：macOS 无正式 RDNA2 核显完整驱动，BIOS 请保持独显直连（Discrete）。
- **独立 GPU 实时瓦数与插电整机功耗**：NullMoth 3.4.1 未编译 `PMGR_PWR_MONITOR_GET_STATUS` (`0x20802607`)，8F06 EC 无独立插电整机电流传感器（电池模式已有真实 `V × |A|` 整机功耗）。
