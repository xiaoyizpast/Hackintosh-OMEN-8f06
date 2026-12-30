[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# RTX 5070 12 GB BAR1, Safe Cache & HiDPI Diagnostic Toolkit (`tools/hidpi/`)

> **Original Author**: [@Game-5040](https://github.com/Game-5040) (MIT License)  
> **Deep-Dive Report**: [`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](../../docs/RTX5070-12GB-BAR1-STATIC-FIX.md) · **Upstream Issue**: [`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752)

This toolkit resolves the **12.4× GPU VA / page-table slowdown** on **RTX 5070 Laptop 12 GB** (`10DE:2D18`, lifting HiDPI animations from `10.5 fps → 153.8 fps`), tunes safe surface-import caches in `nvrm610.conf` (with `NVMTL_FC_SPEC=0` locked to prevent macOS 26 blank icons), eliminates Antigravity's foreground VRAM allocation storm, and enumerates macOS display modes.

> To unlock non-integer scaled Retina HiDPI resolutions (`1440×900`..`2048×1280` @ 240Hz), use [`tools/display-hidpi/install.sh`](../display-hidpi/README.md).

## Utilities Included

| File | Purpose | Privileges / Reboot |
|---|---|---|
| [`test-bar1-16g.sh`](test-bar1-16g.sh) | Enable / benchmark / rollback **16 GB Static BAR1** (`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`). **Only needed on 12 GB+ GPUs** (e.g., RTX 5070 12 GB; RTX 5060 8 GB already uses `static-bar1` out of the box). Includes dual backups + Windows 2-command recovery guide. | `sudo` + 1 reboot |
| [`tune-nvrm-conf.sh`](tune-nvrm-conf.sh) | Apply / rollback 4 verified zero-artifact surface-import cache flags in `/Library/GPUBundles/nvmtl/nvrm610.conf` while locking **`NVMTL_FC_SPEC=0`** (keeps stock 5 lines & `NVMTL_NVENCVT=1`, strips known artifact/stutter flags). | `sudo` + 1 reboot |
| [`fix-nvmtl-icons.sh`](fix-nvmtl-icons.sh) | Reboot-free fix if macOS 26 app icons turned transparent/blank after enabling `NVMTL_FC_SPEC=1`: locks `NVMTL_FC_SPEC=0`, purges poisoned `.fc1` / Mesa / IconServices caches, and restarts icon services with live 128×128 icon verification. | `sudo` / no reboot |
| [`antigravity-smooth.sh`](antigravity-smooth.sh) | Builds ad-hoc signed `~/Applications/Antigravity Smooth.app` (preserves official app signature & updates) launching via `open -a` with `NVMTL_PROCESS_ENV=1`, `NVRM_EVENT_WAIT=1`, `--disable-gpu-memory-buffer-compositor-resources`, and `--disable-zero-copy` (cuts foreground VRAM alloc storm by **99% / 101×**). | No `sudo` / no reboot |
| [`probe-hidpi.sh`](probe-hidpi.sh) | Read-only 5-second quantitative probe sampling `WindowServer` hot stacks plus `debug.nvaccel_*` / `debug.nvrmfb_*` flip rate and VRAM allocation counters. | `sudo` / no reboot |
| [`modes.c`](modes.c) | Enumerates all CoreGraphics display modes and highlights true HiDPI entries (`pixelWidth > logicalWidth`). | No `sudo` / no reboot |

## Quick Usage

```bash
# 1) RTX 5070 12 GB (and 12 GB+ GPUs ONLY): enable 16 GB Static BAR1
sudo bash tools/hidpi/test-bar1-16g.sh apply
# After reboot, verify static-bar1 & 3200x2000 texture benchmark (~4.1 ms):
bash tools/hidpi/test-bar1-16g.sh bench
# Optional: remove temporary ESP backup once verified
sudo bash tools/hidpi/test-bar1-16g.sh cleanup

# 2) Apply safe surface-import caches (locks NVMTL_FC_SPEC=0)
sudo bash tools/hidpi/tune-nvrm-conf.sh apply
# If icons were ever affected by NVMTL_FC_SPEC=1, fix without reboot:
sudo bash tools/hidpi/fix-nvmtl-icons.sh apply

# 3) Install Antigravity anti-VRAM-storm launcher (no sudo / no reboot)
bash tools/hidpi/antigravity-smooth.sh install
bash tools/hidpi/antigravity-smooth.sh status

# 4) Quantitative 5-second verification probe
sudo bash tools/hidpi/probe-hidpi.sh run verify

# 5) Enumerate CoreGraphics HiDPI modes
clang -O2 -o modes tools/hidpi/modes.c -framework CoreGraphics -framework CoreFoundation
./modes
```

---

<a id="简体中文"></a>

# RTX 5070 12 GB 显存分页根治、安全缓存与 HiDPI 诊断工具箱（`tools/hidpi/`）

> **原作者**：[@Game-5040](https://github.com/Game-5040)（MIT License）  
> **完整分析文档**：[`docs/RTX5070-12GB-BAR1-STATIC-FIX.md`](../../docs/RTX5070-12GB-BAR1-STATIC-FIX.md) · **上游反馈**：[`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752)

本目录收录针对 **HP OMEN 16（8F06 · RTX 5070 Laptop 12 GB · NullMoth 3.4.1）** 解决 12 GB 显存分页慢 12.4× 与 HiDPI 卡顿（`10.5 fps → 153.8 fps`）的完整工具链，同时内置 macOS 26 `NVMTL_FC_SPEC=0` 图标防空白修复、Antigravity 前台显存风暴启动器与 CoreGraphics 显示模式枚举工具。

> 如需解锁 `1440×900`..`2048×1280` @ 240Hz 非整数倍 Retina HiDPI 缩放，请参阅 [`tools/display-hidpi/README.md`](../display-hidpi/README.md)。

## 工具清单

| 文件 | 用途 | 权限 / 重启 |
|---|---|---|
| [`test-bar1-16g.sh`](test-bar1-16g.sh) | 写入 / 基准核验 / 回滚 **16 GB Static BAR1**（`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`），根治 5070 12 GB 页表慢 12.4×（`54.1 ms → 4.10 ms`）。**仅 12 GB+ 显卡需要**（RTX 5060 8 GB 默认已走 `static-bar1`，无需运行）。自带双备份与 Windows 恢复指引。 | `sudo` + 1 次重启 |
| [`tune-nvrm-conf.sh`](tune-nvrm-conf.sh) | 写入 / 回滚 `/Library/GPUBundles/nvmtl/nvrm610.conf` 4 项已验证零花屏表面导入缓存，并**锁定 `NVMTL_FC_SPEC=0`**（保留原厂 5 行与 `NVMTL_NVENCVT=1`，自动禁用已知花屏/阻塞项）。 | `sudo` + 1 次重启 |
| [`fix-nvmtl-icons.sh`](fix-nvmtl-icons.sh) | 若曾开启 `NVMTL_FC_SPEC=1` 导致 macOS 26 应用图标大面积变透明/空白，一键锁回 `NVMTL_FC_SPEC=0`、清理脏 `.fc1` / Mesa / IconServices 缓存并重启图标服务（附实时 128×128 像素验收）。 | `sudo` / 免重启 |
| [`antigravity-smooth.sh`](antigravity-smooth.sh) | 构建自签启动器 `~/Applications/Antigravity Smooth.app`（含 `Assets.car` 图标，不动本体签名且免疫自动更新），经 `open -a` 传入 `NVMTL_PROCESS_ENV=1 NVRM_EVENT_WAIT=1` 与 `--disable-gpu-memory-buffer-compositor-resources --disable-zero-copy`，前台显存分配风暴直降 **99%（101×）**。 | 免 `sudo` / 免重启 |
| [`probe-hidpi.sh`](probe-hidpi.sh) | 5 秒只读定量采样 `WindowServer` 热点与 `debug.nvaccel_*` / `debug.nvrmfb_*` 帧率、显存分配及锁等待计数（输出 ≤ 40 行）。 | `sudo` / 免重启 |
| [`modes.c`](modes.c) | 枚举 CoreGraphics 实际暴露的所有显示模式并标出真 HiDPI 项（`像素宽 > 逻辑宽`）。 | 免 `sudo` / 免重启 |

## 常用命令

```bash
# 1) 仅 12 GB+ 显卡（如 RTX 5070 12 GB）：开启 16 GB Static BAR1
sudo bash tools/hidpi/test-bar1-16g.sh apply
# 重启后核验 static-bar1 与 3200x2000 纹理耗时（应降至 ~4.1 ms）：
bash tools/hidpi/test-bar1-16g.sh bench
# 确认无误后清理 ESP 临时备份：
sudo bash tools/hidpi/test-bar1-16g.sh cleanup

# 2) 应用 4 项安全表面导入缓存（已锁定 NVMTL_FC_SPEC=0）
sudo bash tools/hidpi/tune-nvrm-conf.sh apply
# 若此前因 NVMTL_FC_SPEC=1 出现图标空白，可免重启修复：
sudo bash tools/hidpi/fix-nvmtl-icons.sh apply

# 3) 安装 Antigravity 防显存风暴启动器（免 sudo / 免重启）
bash tools/hidpi/antigravity-smooth.sh install
bash tools/hidpi/antigravity-smooth.sh status

# 4) 5 秒定量采样验收流畅度
sudo bash tools/hidpi/probe-hidpi.sh run verify

# 5) 枚举 CoreGraphics HiDPI 显示模式
clang -O2 -o modes tools/hidpi/modes.c -framework CoreGraphics -framework CoreFoundation
./modes
```
