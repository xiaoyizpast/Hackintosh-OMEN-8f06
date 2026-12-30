[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# RTX 5070 Laptop 12 GB Slow VRAM Paging Fix: 16 GB Static BAR1 + Safe Caches (`10.5 → 153.8 fps`)

> **Original Author & Investigation**: [@Game-5040](https://github.com/Game-5040) (MIT License)  
> **Source Issue**: [#5](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/5) · **Upstream Report**: [`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752)  
> **Verified On**: HP OMEN 16 (`103c:8f06`) · Ryzen 9 9955HX · RTX 5070 Laptop 12 GB (`10DE:2D18`) vs Control RTX 5060 Laptop 8 GB (`10DE:2D19`) · NullMoth **3.4.1** · macOS **26.7.3 (`25G342`)**

## 1. Root Cause Summary

On bit-identical macOS `26.7.3` + NullMoth `3.4.1` installations on two HP OMEN 16 (`8F06`) laptops:
- **RTX 5060 Laptop 8 GB (`VRAM = 8151 MB ≤ BAR1 8192 MB`)** fits 100% of VRAM inside NullMoth's 8 GB BAR1 cap and activates **`scanout static-bar1`**. A `3200×2000` `MTLStorageModePrivate` texture alloc + free takes only **`4.37 ms`**.
- **RTX 5070 Laptop 12 GB (`VRAM = 12231 MB > BAR1 8192 MB`)** exceeds `NVRM::placeLargeBar1()`'s hardcoded 8 GB (`0x2000` / `1 << 33`) cap, falling back to **`scanout by-handle`**. Every GPU VA / page-table operation (`NV50_MEMORY_VIRTUAL` + `MAP_MEMORY_DMA` + `FREE`) regresses by **12.4×** (`54.1 ms` per `3200×2000` texture, linearly ~2.1 ms/MB on 64 KB PTEs), dropping `1600×1000` HiDPI fullscreen space-switch animations to **`10.5 fps`** (`WindowServer` main thread blocked 80.3% inside `NVRMUserClient::esc`'s global `_IOLockLock`).

> **Disproven path (do not waste time retrying)**: `nvregdwords=RMInstLoc=0x01000001` (relocating `GMMU PDE/PTE` to coherent sysmem) booted cleanly and took effect, yet `3200×2000` remained `46.5–54.5 ms` (and pure sysmem `MTLStorageModeShared` was also `50.8 ms` with `sys=242.2 ms / nvcsw=0`), ruling out page-table placement itself.

## 2. Root Fix: 16 GB Static BAR1 (13.0× Faster VA Ops, 12 GB+ GPUs Only)

> **Applies to 12 GB+ GPUs only (e.g., RTX 5070 Laptop 12 GB).** RTX 5060 8 GB already runs `static-bar1` with the default repository `config.plist` (`ResizeAppleGpuBars = 0`, `ResizeGpuBars = -1`), so the default EFI template is intentionally left unchanged to preserve early boot progress bars for 8 GB users.

Run the automated script (dual backups to `~/EFI-Backups/` and ESP, `plutil` + read-back verification, one-command rollback):

```bash
sudo bash tools/hidpi/test-bar1-16g.sh apply
# Reboot once, then verify static-bar1 & 3200x2000 texture benchmark:
bash tools/hidpi/test-bar1-16g.sh bench
# Optional: remove temporary ESP backup once verified:
sudo bash tools/hidpi/test-bar1-16g.sh cleanup
```

The script applies **only 3 changes** in `EFI/OC/config.plist`:
- `UEFI.Quirks.ResizeGpuBars = 14` (was `-1`)
- `Booter.Quirks.ResizeAppleGpuBars = -1` (was `0`, which forced BAR1 to 64 MB before NVRM took over)
- `NVRAM.Add[7C436110-...].boot-args` appends `-nvrmkeepbar1` (prevents `NVRM::placeLargeBar1()` from truncating 16 GB BAR1 back down to 8 GB)

### Verified Results After Reboot
- **`ioreg`**: `"nvrm-bar1-firmware-mb" = 16384`, `"nvrm-bar1-mb" = 16384`, `"nvrm-rebar" = "on"`, `"VRAM,totalMB" = 12231`
- **`NVRM` boot log**:
  - `NVRM-xnu: bar1: PLACED — BAR1 16384 MB live at 0xf800000000`
  - `NVRM-xnu: gpu profile: Blackwell GB206, ..., BAR1 16384 MB of 12231 MB VRAM -> scanout static-bar1`
- **`3200×2000` Private Texture benchmark**:
  - Before (`8 GB BAR1 / by-handle`): `alloc=24.8–29.4 ms / free=25.7–28.0 ms` (total **`54.1 ms`**)
  - After (`16 GB BAR1 / static-bar1`): `alloc=2.21–2.90 ms / free=1.90–2.03 ms` (steady **`4.10–4.20 ms`**, **13.0× faster** — slightly faster than RTX 5060 8 GB at `4.37 ms`)

## 3. Stacking Safe Surface-Import Caches (`10.5 → 40.8 → 153.8 fps`)

After enabling 16 GB BAR1 (`40.8 fps`), `WindowServer` sampling revealed **75.3%** of remaining frame time went into repeated `nvmtl_surface_image_create → nvRmApiSurfShare` imports (262 imports / 2,930 MB per 5.4 s). Enabling the verified zero-artifact cache flags via [`tools/hidpi/tune-nvrm-conf.sh`](../tools/hidpi/tune-nvrm-conf.sh) eliminates the bottleneck:

```bash
sudo bash tools/hidpi/tune-nvrm-conf.sh apply
```

Flags written to `/Library/GPUBundles/nvmtl/nvrm610.conf` (keeping stock 5 lines and `NVMTL_NVENCVT=1`):
- `NVMTL_SURF_IMPORT_CACHE=1`
- `NVMTL_HOST_PAGES_SHARE=1`
- `NVMTL_SURF_IMPORT_CACHE_MAX_MB=2048`
- `NVMTL_SURF_IMPORT_CACHE_IDLE_MS=3600000`
- **`NVMTL_FC_SPEC=0` (locked — updated 2026-12-29)**

> **Critical macOS 26 Icon Pitfall (`NVMTL_FC_SPEC=0`)**: Although early 12-15 benchmarks included `NVMTL_FC_SPEC=1`, @Game-5040 subsequently confirmed on 2026-12-29 that `NVMTL_FC_SPEC=1` breaks macOS 26 RenderBox function-constant shaders and poisons `.fc1.*.spv` caches, rendering static app icons completely transparent/blank. `tune-nvrm-conf.sh` now **locks `NVMTL_FC_SPEC=0`**; if your icons were already affected, run `sudo bash tools/hidpi/fix-nvmtl-icons.sh apply` (no reboot required).

### Three-Stage Benchmark Comparison

| Stage | Configuration | HiDPI FPS | 5.5 s VRAM Alloc (count / total) | drop / late / timeout | Primary Bottleneck |
|---|---|---:|---:|---|---|
| Baseline (stutter) | 8 GB BAR1 + stock conf | `10.5 fps` | 179 / `1,965 MB` | 0 / 0 / `+1` | 80.3% blocked on VA page-table lock |
| + 16 GB BAR1 | 16 GB BAR1 (`static-bar1`) + stock conf | `40.8 fps` | 262 / `2,930 MB` | 0 / 0 / `+0` | 75.3% in repeated `nvRmApiSurfShare` |
| **Final (butter-smooth)** | **16 GB BAR1 + safe caches + `gpuboost=1`** | **`153.8 fps` (14.6×)** | **14 / `63.8 MB` (-97.8%)** | **0 / 0 / `+0`** | **Unblocked, pure Metal rendering (GPU 66%)** |

## 4. Antigravity Foreground VRAM Storm Fix & Known Cosmetic Note

1. **Antigravity (Electron/Chromium) foreground VRAM storm (`-99% / 101×`)**:
   - Antigravity enables `--enable-zero-copy --enable-gpu-memory-buffer-compositor-resources` by default, allocating/freeing `11.5 MB` (`0xb80000`) `IOSurface` buffers ~50×/sec (`273` allocs / `3,099 MB` in 5.5 s, dragging `1280×800 HiDPI` down to `37.0 fps`).
   - Run `bash tools/hidpi/antigravity-smooth.sh install` (no `sudo`, no reboot) to build an ad-hoc signed `~/Applications/Antigravity Smooth.app` wrapper (preserves `/Applications/Antigravity.app`'s official signature and auto-updates) passing `NVMTL_PROCESS_ENV=1 NVRM_EVENT_WAIT=1` and `--disable-gpu-memory-buffer-compositor-resources --disable-zero-copy`. Foreground 5.4 s VRAM allocations drop to **`5` allocs / `30.6 MB` (-99%)**.
2. **Early boot progress bar freeze/blank (~5–8 s cosmetic only)**:
   - Because NullMoth 3.4.1's `NVRM::placeLargeBar1()` hardcodes an 8 GB ceiling, keeping 16 GB BAR1 via OpenCore (`ResizeGpuBars=14` + `ResizeAppleGpuBars=-1` + `-nvrmkeepbar1`) leaves the early `boot.efi` / `IOPCIFamily` progress bar frozen or blank for ~5–8 s until `NVRMFB` initializes scanout. This is purely cosmetic and tracked upstream in [`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752).

---

<a id="简体中文"></a>

# RTX 5070 Laptop 12 GB 显存分页慢根治方案：16 GB Static BAR1 + 安全缓存（`10.5 → 153.8 fps`）

> **原创作者与深度排查**：[@Game-5040](https://github.com/Game-5040)（MIT License）  
> **来源 Issue**：[#5](https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06/issues/5) · **上游反馈**：[`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752)  
> **实测平台**：HP OMEN 16（`103c:8f06`）· Ryzen 9 9955HX · RTX 5070 Laptop 12 GB（`10DE:2D18`）对照 RTX 5060 Laptop 8 GB（`10DE:2D19`）· NullMoth **3.4.1** · macOS **26.7.3（`25G342`）**

## 一、根因定位

在两台硬件同平台、系统与驱动二进制 SHA-256 完全一致（macOS `26.7.3` + NullMoth `3.4.1`）的 HP OMEN 16（`8F06`）上对照实测发现：
- **RTX 5060 Laptop 8 GB（`VRAM = 8151 MB ≤ BAR1 8192 MB`）**：全部显存落在 NullMoth 默认 8 GB BAR1 窗口内，触发 **`scanout static-bar1`**，`3200×2000` `MTLStorageModePrivate` 纹理分配 + 释放仅耗时 **`4.37 ms`**。
- **RTX 5070 Laptop 12 GB（`VRAM = 12231 MB > BAR1 8192 MB`）**：由于 NullMoth 3.4.1 的 `NVRM::placeLargeBar1()` 自动放大 BAR1 硬编码封顶 8 GB（`0x2000` / `1 << 33`），超过 8 GB 显存后被迫退回 **`scanout by-handle`**，导致每次 GPU VA / 页表操作（`NV50_MEMORY_VIRTUAL` + `MAP_MEMORY_DMA` + `FREE`）慢 **12.4×**（`3200×2000` 纹理需 **`54.1 ms`**，按 64 KB PTE 呈线性 ~2.1 ms/MB），`1600×1000` HiDPI 全屏切换动画跌至 **`10.5 fps`**（`WindowServer` 主线程 80.3% 卡死在 `NVRMUserClient::esc` 全局 `_IOLockLock`）。

> **已证伪路径（永久不再折腾）**：`nvregdwords=RMInstLoc=0x01000001`（将 `GMMU PDE/PTE` 搬到一致性系统内存）可安全进桌面且确认生效，但 `3200×2000` 仍为 `46.5–54.5 ms`；同时测得纯系统内存 `MTLStorageModeShared` 同样 `50.8 ms`、`5×` 核态耗时 `sys=242.2 ms / nvcsw=0`，排除了 VRAM 页表位置本身。

## 二、根治方案：启用 16 GB Static BAR1（单步提速 13.0×，仅 12 GB+ 显卡需要）

> **仅 12 GB 及以上显存机型（如 RTX 5070 Laptop 12 GB）需要执行。** RTX 5060 8 GB 使用仓库默认 `config.plist`（`ResizeAppleGpuBars = 0`、`ResizeGpuBars = -1`）已自动触发 `static-bar1`，因此仓库默认 EFI 模板保持原样，避免影响 8 GB 机型的开机早期苹果进度条。

在 macOS 终端运行一键脚本（自带 `~/EFI-Backups/` 与 ESP 双备份、`plutil` + 读回校验与一键回滚）：

```bash
sudo bash tools/hidpi/test-bar1-16g.sh apply
# 重启 1 次后，运行基准与 ioreg 核验：
bash tools/hidpi/test-bar1-16g.sh bench
# 确认稳定后可清理 ESP 临时备份：
sudo bash tools/hidpi/test-bar1-16g.sh cleanup
```

脚本仅修改 `EFI/OC/config.plist` 中三项：
- `UEFI.Quirks.ResizeGpuBars = 14`（原 `-1`）
- `Booter.Quirks.ResizeAppleGpuBars = -1`（原 `0`，此前一直把 BAR1 压成 64 MB）
- `NVRAM.Add[7C436110-...].boot-args` 增加 `-nvrmkeepbar1`（防止 `NVRM::placeLargeBar1()` 截断回 8 GB）

### 实测核验数据
- **`ioreg`**：`"nvrm-bar1-firmware-mb" = 16384`、`"nvrm-bar1-mb" = 16384`、`"nvrm-rebar" = "on"`、`"VRAM,totalMB" = 12231`
- **`NVRM` 启动日志**：
  - `NVRM-xnu: bar1: PLACED — BAR1 16384 MB live at 0xf800000000`
  - `NVRM-xnu: gpu profile: Blackwell GB206, ..., BAR1 16384 MB of 12231 MB VRAM -> scanout static-bar1`
- **`3200×2000` Private Texture 基准**（原厂 5 行 + `NVMTL_NVENCVT=1`）：
  - **修复前（8 GB BAR1 / `by-handle`）**：`alloc=24.8–29.4 ms / free=25.7–28.0 ms`（合计 **`54.1 ms`**）
  - **修复后（16 GB BAR1 / `static-bar1`）**：`alloc=2.21–2.90 ms / free=1.90–2.03 ms`（稳态 **`4.10–4.20 ms`，提速 13.0×**，略快于 RTX 5060 8 GB 的 `4.37 ms`）

## 三、叠加安全表面导入缓存最终实测（三阶段对比）

在 16 GB BAR1 生效后（`40.8 fps`），采样抓到剩余 **75.3%** 帧时间堵在重复的 `nvmtl_surface_image_create → nvRmApiSurfShare`（5.4 s 重复导入 262 次 / 2,930 MB）。通过 [`tools/hidpi/tune-nvrm-conf.sh`](../tools/hidpi/tune-nvrm-conf.sh) 启用 4 项已验证零花屏表面导入缓存后彻底起飞：

```bash
sudo bash tools/hidpi/tune-nvrm-conf.sh apply
```

写入 `/Library/GPUBundles/nvmtl/nvrm610.conf` 的参数（保留原厂 5 行与 `NVMTL_NVENCVT=1`）：
- `NVMTL_SURF_IMPORT_CACHE=1`
- `NVMTL_HOST_PAGES_SHARE=1`
- `NVMTL_SURF_IMPORT_CACHE_MAX_MB=2048`
- `NVMTL_SURF_IMPORT_CACHE_IDLE_MS=3600000`
- **`NVMTL_FC_SPEC=0`（已锁定，同步 2026-12-29 避坑修正）**

> **重要避坑更新（`NVMTL_FC_SPEC=0`）**：12-15 早期测试曾包含 `NVMTL_FC_SPEC=1`，但 @Game-5040 在 2026-12-29 进一步实测证实 `NVMTL_FC_SPEC=1` 会与 macOS 26 RenderBox 函数常量着色器冲突并污染 `.fc1.*.spv` 缓存，导致静态 App 图标大面积变透明空白。因此当前 `tune-nvrm-conf.sh` 已**永久锁定 `NVMTL_FC_SPEC=0`**；若此前受影响，直接运行 `sudo bash tools/hidpi/fix-nvmtl-icons.sh apply` 即可免重启修复。

### 三阶段对比数据

| 阶段 | 配置 | HiDPI 帧率 | 5.5 s 显存分配（次 / 总量） | drop / late / timeout | 主瓶颈 |
|---|---|---:|---:|---|---|
| 基线（卡顿） | 8 GB BAR1 + 原厂 conf | `10.5 fps` | 179 次 / `1,965 MB` | 0 / 0 / `+1` | 80.3% 卡在 VA 页表锁 |
| + 16 GB BAR1 | 16 GB BAR1 (`static-bar1`) + 原厂 conf | `40.8 fps` | 262 次 / `2,930 MB` | 0 / 0 / `+0` | 75.3% 卡在重复 `nvRmApiSurfShare` |
| **终版（德芙级丝滑）** | **16 GB BAR1 + 安全缓存 + `gpuboost=1`** | **`153.8 fps`（14.6×）** | **14 次 / `63.8 MB`（-97.8%）** | **0 / 0 / `+0`** | **无阻塞，纯 Metal 渲染（GPU 66%）** |

## 四、附带收尾与已知小现象

1. **Antigravity 前台显存风暴根治与持久化**：
   - Antigravity（Electron/Chromium）默认开启 `--enable-zero-copy --enable-gpu-memory-buffer-compositor-resources`，前台可见时每帧新建/销毁 `11.5 MB`（`0xb80000`）`IOSurface`，触发每秒 ~50 次内核 `os_map_kernel_space`（5.5 s 分配 `273 次 / 3,099 MB`，将 `1280×800 HiDPI` 拖回 `37.0 fps`）。
   - 运行 `bash tools/hidpi/antigravity-smooth.sh install`（免 `sudo`、免重启），生成自签启动器 `~/Applications/Antigravity Smooth.app`（含 `Assets.car` 图标，不动 `/Applications/Antigravity.app` 本体签名且免疫自动更新），经 `open -a` 传入 `NVMTL_PROCESS_ENV=1 NVRM_EVENT_WAIT=1` 与 `--disable-gpu-memory-buffer-compositor-resources --disable-zero-copy`。前台 5.4 s `VRAM alloc` 降至 **`5 次 / 30.6 MB`（降 99% / 101×）**。
2. **开机早期进度条定格/不出现（纯视觉现象，等待上游）**：
   - 反汇编证实 NullMoth 3.4.1 的 `NVRM::placeLargeBar1()` 自动放大 BAR1 硬编码封顶 8 GB，必须依赖 OpenCore 维持 16 GB BAR1；期间 `IOPCIFamily` 到 `NVRMFB` 接管前的 ~5–8 s 控制台未解码属纯视觉现象。已向上游提交 [`nullmoth/nvidia-macos-driver#752`](https://github.com/nullmoth/nvidia-macos-driver/issues/752) 建议 12 GB+ 显卡自动放大至 16 GB BAR1。
