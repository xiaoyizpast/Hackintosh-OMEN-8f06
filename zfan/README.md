# Zfan —— HP HyperX OMEN PRO 16（8F06）风扇 / 频率 / 功耗墙控制

[English](README.en.md)

**风扇控制 + CPU 精确频率上限（CPPC）+ CPU 功耗墙（EC `0x37/0x38`）源码已支持（2.4.0 / `ECFanPMIO` 0.2）。**

> ✅ **已更新（macOS 26.7.3 实机编译与验证通过）**：仓库内 `zfan/kext/ECFanPMIO.kext` 已更新为 **`0.2`** 预编译二进制（已通过 `_kmod_info` 校验，macOS 26.7.3 实测 `kern.cppc` 与 `kern.ecpl` 全部生效）。如需从源码重新编译 `Zfan.app` 或修改代码，可运行 `bash zfan/build.sh` 后再执行 `sudo bash zfan/setup.sh`。

| 项目 | 说明 |
|---|---|
| 机型 | HP HyperX OMEN PRO 16（主板 `103c:8f06`） |
| 系统 | macOS 12+（本机在 macOS 26.x 验证） |
| 风扇控制 | EC 手动模式 `0x62=0x0E`，目标 `0x34/0x35`（单位 100 RPM，硬上限 5000 RPM） |
| **CPU 功耗墙** | **纯写 EC `0x37` (`OSPL`) / `0x38` (`OSPT`)**（单位 1W，安全范围 `15–85W` / `0xFE` 不限，无需 WMI/SMI） |
| **CPU 频率上限** | **全核写 AMD `MSR_AMD_CPPC_REQ` (`0xC00102B3`)**（`MinPerf=37`、`MaxPerf=37–226`、`EPP=0–255`，SMU 自动安全配压） |
| 转速 / 温度 | EC `0xB0–0xB3` / `0x57` / `0xB7` |
| CPU 功耗 / 频率 | RAPL (`0xC0010299/B`) / APERF-MPERF (`0xE7/E8`) |
| 作者 | xiaoyizpast · MIT |

## 2.4.0 更新（2026-12-09）

- **`ECFanPMIO.kext` 0.2**：
  - 新增 `kern.cppc` / `kern.cppc_set`：先经 CPUID 校验 `AuthenticAMD` + `X86_FEATURE_CPPC` (`0x80000008 EBX[27]`)，再通过 `mp_rendezvous_no_intrs` 全核同步写入 `MSR 0xC00102B3`（并确保 `0xC00102B1` 开启），强制钳位在 `CPPC_CAP1` `[lowest, highest]` 范围内
  - 新增 `kern.ecpl` / `kern.ecpl_set`：直接读写 EC `0x37 (OSPL)` / `0x38 (OSPT)`（实测在停用 `HPOmenCap` 后 100% 纯 EC 固件生效，25W 稳锁 `25.0 ± 0.1W`）
  - 新增 `IOLock` EC 并发互斥锁与双读一致性校验（过滤并发轮询偶发的 `0x90` 脏读）
  - 修正 `kern.ecwrite` 白名单，新增 `0x37 / 0x38 / 0x39`（原注释误把电池寄存器 `0x30 BTPL` 当作 PL1）
- **`Zfan.app` 2.4.0 & `fan` CLI & `zfan-boot.sh`**：
  - 性能页新增 4 套一键预设（`续航 25W` / `办公 35W ★` / `均衡 45W` / `满血 55W`）、CPPC `MaxPerf` 下拉与 EC 功耗墙下拉
  - 电池自动省电升级为 `25W + CPPC 37:76:255`，增加状态防抖并在插回 AC 后自动恢复用户配置
  - 新增 `zfan/build.sh`（macOS 无需 Xcode 工程一键编译 `.kext` + `Zfan.app`）
  - 向下兼容旧版 `0.1` kext（未检测到 `kern.cppc` / `kern.ecpl` 时自动回退到原 `EPP` 逻辑）

## 2.3.1 更新

- 启动时恢复上次保存的 EPP / CPB / 电池策略 / 风扇预设 / 曲线
- 修复 LaunchAgent 路径（`Fan Control.app` → `Zfan.app`）
- 新增开机守护：登录前按 `/Users/Shared/zfan-state.plist` 接管
- 风扇请求硬上限：App 90%，kext 5000 RPM，避免 6000+ 过冲
- 睡眠自动切 `auto`，唤醒恢复配置

## 推荐预设（9955HX + 8F06 实测标定）

线性区（`MaxPerf = 45–155`）满足 $\text{Freq (MHz)} \approx \text{MaxPerf} \times 28.65$（误差 < 0.5%）：

| 预设 | `fan profile` | EC `0x37/0x38` | CPPC `min:max:epp` | 实测频率上限 | 适用场景 |
|---|---|---|---|---|---|
| 续航 / 超静音 | `eco` | `25` (25W) | `37:76:255` | ≈ 2.19 GHz | 电池、纯文字 / 挂机 |
| 日常办公 ★ | `office` | `35` (35W) | `37:115:192` | ≈ 3.30 GHz | 推荐日常，低温静音 |
| 均衡编译 | `balanced` | `45` (45W) | `37:135:128` | ≈ 3.87 GHz | 甜点上限，避免冲 98°C |
| 满血默认 | `full` | `55` (55W) | `37:226:0` | 满血 | 原厂平衡默认 |

## 编译与一键安装（macOS）

```bash
# 1. 需要 Xcode Command Line Tools（xcode-select --install）
bash zfan/build.sh

# 2. 写入 EFI、安装 Zfan.app / fan CLI / 开机守护
sudo bash zfan/setup.sh
```

安装完成后**重启一次**，验证：

```bash
sysctl kern.cppc kern.ecpl kern.ecfan
fan profile office
```

## 命令行

```bash
# 风扇
fan status / 70 / max / auto

# 一键功耗 + 频率预设
fan profile eco       # 25W + ~2.19 GHz + EPP 255
fan profile office    # 35W + ~3.30 GHz + EPP 192（推荐）
fan profile balanced  # 45W + ~3.87 GHz + EPP 128
fan profile full      # 55W + 满血 + EPP 0

# 单独调 CPU 功耗墙（EC 0x37 OSPL / 0x38 OSPT）
fan power status
fan power 35          # 15–85W（同时写 0x37 和 0x38）
fan power 45:25       # 分别写 OSPL:OSPT
fan power default     # 恢复 55W
fan power unlimited   # 写入 0xFE（不限）

# 单独调 CPU 频率上限（CPPC MSR 0xC00102B3）
fan cppc status
fan cppc mhz=3300     # 自动按 /28.65 换算 MaxPerf
fan cppc max=115      # 37–226
fan cppc 37:115:192   # min:max:epp 原子写入
fan cppc reset        # 恢复 37:226:0

# 旧版 EPP 工具（兼容保留）
amd-epp status / value 255 / cpb off
```

## 安全与风险

- kext **启动时不访问 EC、不写任何 MSR**，仅在 `sysctl` 或 App 显式请求时执行
- **绝不修改电压与 P-State 表（`0xC0010064`）**，CPPC 由 SMU 内部自动安全配压
- EC 事务带 `IOLock` 互斥、IBF/OBF 超时与双读校验；功耗墙硬钳位 `15–85W`（另允许 `0xFE`）
- 极端情况下 EC 状态异常：`fan auto`、`fan power default` 或**彻底关机**即可恢复
- **注**：CPPC 与 EC `0x37/0x38` 行为已在 Windows 下通过 PawnIO（停用 `HPOmenCap`）完成硬件实测验证；macOS 端内核加载与生效请以 `sysctl kern.cppc kern.ecpl` + `kern.cpupower` 实测为准（参见 [PITFALLS-2.md](../PITFALLS-2.md#0-cpu-功耗与频率限制已突破2026-12-09-更新)）。

## 数据来源与状态

| 指标 / 控制 | 来源 | 状态 |
|---|---|---|
| CPU / GPU 温度 | EC `0x57` / `0xB7` | ✅ |
| 风扇转速 / 控制 | EC `0xB0–0xB3` / `0x34–0x35` | ✅ |
| CPU 频率读取 / 上限 | APERF-MPERF / CPPC `0xC00102B3` | ✅（需编译 0.2 kext 并重启） |
| CPU 功耗读取 / 功耗墙 | RAPL / EC `0x37–0x38` | ✅（需编译 0.2 kext 并重启） |
| GPU 功耗 / 频率 | 驱动不暴露 | ❌ |

## 许可

MIT，作者 xiaoyizpast。
