# 实测状态记录

测试环境：HP HyperX OMEN PRO 16（8F06）· Ryzen 9 9955HX · RTX 5060 Laptop ·
macOS 26.7.3 (25G342) · OpenCore 1.0.9 · NullMoth 3.4.1

| 项目 | 状态 | 验证方式 |
|---|---|---|
| 开机 / 引导 | ✅ | 正常进桌面 |
| 显卡 Metal 4 | ✅ | `system_profiler SPDisplaysDataType` 显示 Metal 4 |
| 内屏 2560×1600@240 | ✅ | 正常（`nvfbhidpi=1` 支持精细 HiDPI 缩放） |
| 外接屏 1080p@300 | ✅ | 正常（扩展模式，支持 `nvfbvrr=1` VRR 与 `nvfbhdr=1` HDR10） |
| Wi-Fi MT7925 | ✅ | **原生前端**：WTLWireless 0.15.5，CoreWLAN / `en1`，26.7.3（25G342） |
| 蓝牙 MT7925 | ✅ | `State: On`、`THIRD_PARTY_DONGLE`、可配对 |
| 音频输出 | ✅ | 内置扬声器有声（支持 BlackHole + CamillaDSP 10 段 EQ） |
| 亮度调节 | ✅ | `AppleBacklightDisplay`，`NVRMBacklightHandler` |
| 电池电量 | ✅ | 百分比/健康度正常 |
| 交流电状态 | ✅ | 由 SSDT-AC 修正（EC `0x40` bit0） |
| 触控板 | ✅ | 多指手势正常（`SYNA3533` / VoodooI2C 2.9.1） |
| 键盘 | ✅ | 正常 |
| 摄像头 | ✅ | UVC 正常 |
| 有线网卡 | ✅ | RTL8111（3.0.4）正常 |
| USB 网络共享 | ✅ | HoRNDIS 正常 |
| 合盖模式 | ✅ | 外接屏时禁睡，合盖熄内屏（守护脚本） |
| 内置麦克风 | ✅ | **已解决**：[Game-5040/acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos)（MIT）`ACPCapture.kext 0.1.0` + `ACPMicPlugin.driver`，CoreAudio `AMD ACP PDM Microphone`（2ch/48kHz，支持 Siri），实录验证 `peak=0.272 / rms=0.128` |
| H.264 硬解 | ❌ | `VTIsHardwareDecodeSupported` 返回 NO（HEVC 为 YES） |
| 风扇/温度 | ✅ | Zfan 2.4.0 + `ECFanPMIO 0.2`（EC `0x57/0xB7`、`0xB0–0xB3`） |
| CPU 频率 / 功耗 / 限频 / 功耗墙 | ✅ | macOS 26.7.3 实测：`kern.cpufreq=4129`、`kern.cpupower=37.346`、`kern.cppc (min=37 max=135 epp=128)`、`kern.ecpl (ospl=45 ospt=45)` |
| 固件更新 | ✅ 已屏蔽 | `MaxBIOSVersion=true` → `9999.999.999.999.999` |
| 外接屏热插拔 | ⚠️ | 拔插后可能黑屏，重启恢复 |
| 关机速度 | ⚠️ | 偶发 shutdown stall 报告 |

## 复现命令

```bash
# 显卡
system_profiler SPDisplaysDataType | grep -E 'Chipset|Metal|Resolution'

# 蓝牙
system_profiler SPBluetoothDataType | head -14

# 声卡
system_profiler SPAudioDataType | grep -A4 ALC245

# 电池
pmset -g batt
```
