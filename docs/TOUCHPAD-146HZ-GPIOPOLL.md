[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Trackpad 146 Hz Zero-Drop Fix (`vi2cgp=1`): AMD GPIO Pin-Level Gated Polling + Hardware Scan Time

> **Standalone GPL-3.0 Driver & Patch Repository**: **[Game-5040/voodooi2chid-amd-gpiopoll](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)**  
> *(Hosted externally to preserve this repository's strict MIT-only / zero-GPL-binary policy.)*

## 1. Root Cause (Measured on HP OMEN 16 8F06 · `SYNA3533`)

On Ryzen 9 9955HX (`AMDI0030` GPIO / legacy IRQ 7), enabling VoodooI2C interrupt mode hangs macOS during boot, forcing `-vi2c-force-polling`. Simultaneous capture of `MultitouchSupport` callbacks and raw HID Report ID 3 (`p0-measure.sh`) revealed why stock blind polling feels choppy:

- **Native hardware is fast (`147.1 Hz` / `6.80 ms`)** and embeds a 100 µs hardware `Scan Time` (`0x0D/0x56`) in Report ID 3.
- **Stock 2.9.1 blind polling drops 51.4% of frames**: `VoodooI2CHID` issues a blind 64-byte I2C read (~1.5 ms on bus) every ~4.72 ms even when idle. On `478 / 930` intervals, hardware `Scan Time` jumped by `13.6–13.8 ms` (`2 × 6.8 ms`) and arrival jumped to `14.16 ms` (`3 × 4.72 ms`), cutting effective rate to **95.3 Hz** (with local dips to **69 Hz**). Blind reads with I2C STOP conditions collide with/clear in-progress frames on `SYNA3533`.
- **3× timestamp jitter**: Arrival-time stamping makes frame Δt bounce between `4.0 ms` and `15.0 ms` (`SD = 4.25 ms`), causing 2–4× velocity spikes in macOS pointer acceleration.

## 2. Solution: P1 (GPIO Pin-Level Gate) + P2 (Scan Time TS)

Instead of registering IRQ 7 (zero interrupt storm risk), keep `-vi2c-force-polling` and use the patched `VoodooI2CHID` binary from **[Game-5040/voodooi2chid-amd-gpiopoll](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)** with boot-arg **`vi2cgp=1`**:

- **P1 (GPIO pin 8 MMIO level gate)**: Read-only maps AMD FCH GPIO (`0xFED81500`, `0x400` B) after `ready_for_input`. Every **1 ms** while active (**5 ms** when idle >1.5 s), checks pin 8 bit 16 (`ActiveLow`, ~1 µs, **0 I2C traffic**). When HIGH, returns immediately without touching I2C; when LOW, reads full 64-byte report(s) and drops `IOSleep(1)`. Automatically falls back to stock polling on invalid MMIO or stuck-low reads.
- **P2 (Hardware `Scan Time` timestamps)**: Reconstructs monotonic, drift-bounded `AbsoluteTime` from Digitizer `Scan Time` (`0x0D/0x56`, 100 µs/tick) before `forwardReport()`.
- **ABI compatibility**: Built with Xcode 26.5 + `MacKernelSDK` + `MACOSX_DEPLOYMENT_TARGET=10.12` matching official VoodooI2C 2.9.1's 16-byte `VoodooI2CMultitouchEvent` ABI.

## 3. Verified Before / After Benchmarks (10 s Steady 1-Finger Circles)

| Metric | Stock 2.9.1 Blind Polling | **`vi2cgp=1` (P1 + P2)** | Improvement |
|---|---:|---:|---|
| Captured frames (10 s) | 931 | **1,446** | **+55.3%** |
| Effective frame rate | 95.3 Hz (dips to 69 Hz) | **146.3 Hz** (full 147.1 Hz HW) | **+53.5%** |
| Dropped HW frames (`ScanTime > 12 ms`) | 478 / 930 (**51.4%**) | **0 / 1,445 (0.00%)** | **Zero drops** |
| HW `ScanTime Δt` | 6.80–13.80 ms (SD 3.43) | **6.70–6.80 ms (SD 0.02)** | Lossless |
| Host arrival `Δt` | 4.70–14.79 ms (SD 4.23) | **5.84–7.87 ms (SD 0.24)** | **17.6× less jitter** |
| Driver TS `Δt` (MT2 1 ms ticks) | 4.0–15.0 ms (SD 4.25, P50 14.0) | **6.0–9.0 ms (SD 0.48, P50/P95 7.0)** | **8.9× less jitter** |
| `> 12 ms` stutter events | 478 | **0** | **100% eliminated** |

## 4. Quick Install & Rollback

```bash
git clone https://github.com/Game-5040/voodooi2chid-amd-gpiopoll.git
cd voodooi2chid-amd-gpiopoll
bash scripts/p0-measure.sh 10        # optional baseline measurement
sudo bash scripts/install.sh install # replaces ONLY Contents/MacOS/VoodooI2CHID (vi2cgp=off)
# reboot & confirm: bash scripts/install.sh status  (HID count=1, GPIO Poll=off)
sudo bash scripts/install.sh enable 1
# reboot & verify:  bash scripts/install.sh status && bash scripts/p0-measure.sh 10
# rollback anytime: sudo bash scripts/install.sh rollback
```

---

<a id="简体中文"></a>

# 触控板 146 Hz 零丢帧修复（`vi2cgp=1`）：AMD GPIO 电平门控轮询 + 硬件 Scan Time

> **独立 GPL-3.0 驱动与补丁仓库**：[**Game-5040/voodooi2chid-amd-gpiopoll**](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll)  
> *（遵循本仓库严格 MIT / 不分发 GPL 二进制原则，驱动产物托管于独立仓库。）*

## 一、根因定位（HP OMEN 16 8F06 · `SYNA3533` 实测）

在 Ryzen 9 9955HX（`AMDI0030` GPIO / 传统 IRQ 7）上，开启 VoodooI2C 中断模式会卡死启动，只能退回 `-vi2c-force-polling`。同时抓 `MultitouchSupport` 回调与原始 HID Report ID 3 后证实，顿挫根因不是轮询慢，而是**盲轮询丢帧 + 3× 时间戳抖动**：

- **硬件原生速度很快**：`SYNA3533` 原生扫描频率 **147.1 Hz（6.80 ms/帧）**，Report ID 3 自带 100 µs 精度硬件 `Scan Time`（`0x0D/0x56`）。
- **官方 2.9.1 盲轮询丢掉 51.4% 的帧**：每 ~4.72 ms 在无数据时仍盲发 64 字节 I2C 读（占总线 ~1.5 ms），`478 / 930` 个间隔里硬件 `Scan Time` 跳 `13.6–13.8 ms`（丢掉 1 帧）、主机到达跳 `14.16 ms`（3 拍轮询），有效帧率被腰斩到 **95.3 Hz**（局部掉到 **69 Hz**）。盲读的 I2C STOP 会撞毁/清掉从设备正在准备的下一帧。
- **3 倍时间戳抖动**：到达时刻打标使帧间隔在 `4.0–15.0 ms` 间剧烈跳变（`SD = 4.25 ms`），导致 macOS 加速曲线估算速度跳变 2–4×。

## 二、方案：P1（GPIO 电平门控）+ P2（Scan Time 时间戳）

保持 `-vi2c-force-polling`（全程不注册 IRQ 7，**零中断风暴风险**），替换来自 [**Game-5040/voodooi2chid-amd-gpiopoll**](https://github.com/Game-5040/voodooi2chid-amd-gpiopoll) 的 `VoodooI2CHID` 二进制并开启启动参数 **`vi2cgp=1`**：

- **P1（GPIO pin 8 电平门控轮询）**：`ready_for_input` 后只读映射 AMD FCH GPIO MMIO（`0xFED81500`，`0x400` 字节）。活跃期每 **1 ms**（空闲 >1.5 s 降为 **5 ms**）花 ~1 µs 读一次 pin 8 bit 16（`ActiveLow`，**0 I2C 流量**）：高电平直接返回不碰总线；低电平时整包读取 64 字节（最多连读 4 次）并去掉 `IOSleep(1)`。遇无效 MMIO 或连续 100 次卡低读空自动退回原版盲轮询。
- **P2（硬件 `Scan Time` 时间戳重建）**：解析 `0x0D/0x56`（100 µs/tick），在 `forwardReport()` 前按硬件 Δt 重建单调无漂移的 `AbsoluteTime`。
- **ABI 对齐**：使用完整 Xcode 26.5 + `MacKernelSDK` + `MACOSX_DEPLOYMENT_TARGET=10.12` 编译，严格对齐官方 VoodooI2C 2.9.1 的 16 字节 `VoodooI2CMultitouchEvent` ABI。

## 三、实机前后对照（10 s 单指匀速画圈）

| 指标 | 优化前（官方 2.9.1 盲轮询） | 优化后（**`vi2cgp=1` P1+P2**） | 改善 |
|---|---:|---:|---|
| 10 秒有效帧数 | 931 帧 | **1,446 帧** | **+55.3%** |
| 有效帧率 | 95.3 Hz（局部 69 Hz） | **146.3 Hz**（吃满 147.1 Hz） | **+53.5%** |
| 硬件丢帧（`ScanTime > 12 ms`） | 478 / 930（**51.4%**） | **0 / 1,445（0.00%）** | **彻底清零** |
| 硬件 `ScanTime Δt` | 6.80–13.80 ms（SD 3.43） | **6.70–6.80 ms（SD 0.02）** | 满血无丢帧 |
| 主机到达 `Δt` | 4.70–14.79 ms（SD 4.23） | **5.84–7.87 ms（SD 0.24）** | **抖动降 17.6×** |
| 驱动 TS `Δt`（MT2 1 ms 刻度） | 4.0–15.0 ms（SD 4.25，P50 14.0） | **6.0–9.0 ms（SD 0.48，P50/P95 7.0）** | **抖动降 8.9×** |
| `> 12 ms` 卡顿次数 | 478 次 | **0 次** | **100% 消除** |

## 四、快速安装与回滚

```bash
git clone https://github.com/Game-5040/voodooi2chid-amd-gpiopoll.git
cd voodooi2chid-amd-gpiopoll
bash scripts/p0-measure.sh 10        # 可选：先测基线
sudo bash scripts/install.sh install # 仅替换 Contents/MacOS/VoodooI2CHID（默认 vi2cgp=off）
# 重启确认基线正常：bash scripts/install.sh status（HID count=1, GPIO Poll=off）
sudo bash scripts/install.sh enable 1
# 重启验收：bash scripts/install.sh status && bash scripts/p0-measure.sh 10
# 随时一键回滚：sudo bash scripts/install.sh rollback
```
