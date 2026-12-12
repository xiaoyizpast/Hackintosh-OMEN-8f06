[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# System Animation Stutter, 240Hz High-Refresh & UI Flicker Troubleshooting Guide

> **Author**: [@xiaoyizpast](https://github.com/xiaoyizpast) (MIT License)  
> **Verified On**: HP HyperX OMEN PRO 16 (`8F06`) · AMD Ryzen 9 9955HX · NVIDIA RTX 5060 Laptop · NullMoth **3.4.1** · macOS **26.7.3 (`25G342`)** · Internal `2560×1600@240Hz` eDP (`06af:8fae`)

This document captures the full on-device diagnosis, measured frame-pacing benchmarks, and verified fixes for **every** cause of macOS UI animation stutter, false 60Hz caps, and Electron UI flicker encountered on HP OMEN 16 (`8F06`) running NullMoth 3.4.1 — **without disabling macOS 26 Liquid Glass (`reduceTransparency` stays off)**.

---

## Quick Summary: The 5 Root Causes & Fixes

| # | Symptom | Root Cause | Verified Fix |
|---|---|---|---|
| **1** | Display claims `240Hz`, feels like `60Hz` | Synchronous Metal flags (`NVMTL_ASYNC_*=0`) in `nvrm610.conf` capped VSync at `66.6 FPS` | Restore clean stock `nvrm610.conf` → VSync jumps to **`225.4 FPS`** (`dt_p50 = 4.17 ms`), HW flip **`244.7 Hz`** |
| **2** | Only `1280×800` (huge) or `2560×1600` (tiny) | Panel EDID exposes integer 2× HiDPI only; missing `nvfbdsr=1` & Display Override | Enable `nvfbhidpi=1 nvfbdsr=1` + run `sudo bash tools/display-hidpi/install.sh` (recommended: `1600×1000` @ 240Hz) |
| **3** | Bottom **Dock** stutters severely on hover | Dock magnification re-rasterizes icons continuously at `3200×2000 @ 240Hz` | Disable Dock magnification: `defaults write com.apple.dock magnification -bool false && killall Dock` |
| **4** | **Stage Manager / Mission Control** short animations drop frames | GPU idles at low-clock **P8** and ramps too slowly for 0.35s desktop transitions | Enable NullMoth **`nvmtl-boost`** (`gpuboost=1`) with **Zfan 3.0.1+** quick toggle & AC/Battery auto-switch |
| **5** | **Global stutter + Electron (Antigravity / VS Code) flicker + Blender crash** | (a) Experimental flags (`NVMTL_TILE_SHADING=1`, etc.) in `nvrm610.conf` caused texture bloat (`1.28 GB` / `972` textures) & null-call crashes; (b) `nvfbvrr=1` DisplayID VRR (`60–240Hz`) conflicted with WindowServer/Chromium; (c) Legacy Zfan polled kernel `IODelay` while closed (`21.2%` idle CPU) | (a) Restore stock `nvrm610.conf` & clear `/Library/NullMoth/experimental`; (b) **Remove `nvfbvrr=1`** from `boot-args` (lock fixed 240Hz); (c) Upgrade to **Zfan 3.1.1** (`0.0%` idle CPU) |

---

## Detailed Breakdown & Verification

### 1. Fixing "Fake 240Hz" (66.6 FPS → 225.4 FPS)

- **Diagnosis**: Measuring real Metal presentation intervals and `sysctl debug.nvrmfb_flip_n` revealed VSync was stuck at `66.6 FPS` even though System Settings reported `240Hz`.
- **Cause**: Enabling synchronous submission flags (`NVMTL_ASYNC_*=0`) in `/Library/GPUBundles/nvmtl/nvrm610.conf` serialized GPU frame submission.
- **Fix**: Keep `/Library/GPUBundles/nvmtl/nvrm610.conf` at **stock NullMoth 3.4.1 defaults**. After removing sync flags, measured VSync rose to `225.4 FPS` (`dt_p50 = 4.17 ms`) and hardware framebuffer flips hit `244.7 Hz`.

### 2. Unlocking Smooth Non-Integer 240Hz Retina HiDPI

- **Cause**: The internal eDP panel (`DisplayVendorID 0x6af / DisplayProductID 0x8fae`) advertises DisplayID v2.0 `2560×1600@240Hz` (`pclk = 1175.04 MHz`), but macOS only exposes integer 2× (`1280×800`) unless both scaled backing buffers (`nvfbdsr=1`) and an Apple Retina Display Override are present.
- **Fix**:
  1. Ensure `boot-args` contains `nvfbhidpi=1 nvfbdsr=1`.
  2. Run:
     ```bash
     sudo bash tools/display-hidpi/install.sh
     ```
  3. Reboot and select **`1600×1000` (HiDPI, `3200×2000` backing store) @ 240Hz** (or `1440×900` / `1680×1050` / `1728×1080` / `1920×1200` / `2048×1280`).

### 3. Eliminating Bottom Dock Hover Stutter

- **Cause**: At `3200×2000 @ 240Hz`, hovering across the Dock with magnification enabled forces WindowServer to continuously re-rasterize icons at 240Hz.
- **Fix**:
  ```bash
  defaults write com.apple.dock magnification -bool false
  killall Dock
  ```
  (Automatically applied by `tools/display-hidpi/install.sh` and the macOS GUI assistant's One-Click Troubleshooting.)

### 4. Eliminating Stage Manager & Mission Control Animation Drops

- **Cause**: When the desktop is idle, RTX 5060/5070 drops to **P8** power state. Short ~0.35s macOS animations (Stage Manager switching, Mission Control, Launchpad) finish or stall before the GPU ramps up from P8.
- **Fix**:
  1. Enable NullMoth's official **`nvmtl-boost`** daemon (`/Library/NullMoth/boost/nvmtl-boost`, `gpuboost=1`).
  2. Use **Zfan 3.0.1+** (included in `Zfan-3.1.1-macos.dmg`), which integrates a one-click **`GPU满频` / `GPU节能`** capsule toggle and **automatic AC/Battery switching** (on AC → boost ON for 240Hz fluidity; on Battery → boost OFF to save power; dual-sample debounced, manual override persists until next plug/unplug).

### 5. Eliminating Global Stutter, Electron UI Flicker & Background CPU Spikes

If animations suddenly start stuttering globally and Chromium/Electron apps (Antigravity, VS Code, Discord, Chrome) flicker:

1. **Remove all experimental Blackwell Metal flags** from `/Library/GPUBundles/nvmtl/nvrm610.conf`:
   - Specifically remove `NVMTL_TILE_SHADING=1`, `NVMTL_GPU_ICB=1`, `NVK_HWRT_QUERY=1`, `NVMTL_GAME_GPU_PRIORITY=1`, and remove `/Library/NullMoth/experimental`.
   - `NVMTL_TILE_SHADING=1` was isolated as the direct cause of both Electron UI flicker / VRAM texture bloat (`1.28 GB` / `972` textures) and Blender's null-pointer crash in `MTLShader::bake_current_pipeline_state`.
2. **Disable `nvfbvrr=1` on the built-in eDP panel**:
   - The 8F06 panel advertises DisplayID `0x25` VRR (`60–240Hz`). Enabling `nvfbvrr=1` causes constant refresh-rate oscillation with WindowServer and Electron GPU compositors, producing global stutter and flicker.
   - Remove `nvfbvrr=1` from OpenCore `config.plist → NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82 → boot-args` (also listed in `NVRAM → Delete`) so the internal panel locks cleanly to **fixed 240Hz**.
3. **Avoid external display hardware mirroring**:
   - When mixing an internal display and a high-refresh external monitor (e.g., 1080p@300Hz), always use **Extended Display** mode — never hardware mirroring.
4. **Upgrade to Zfan 3.1.1 (0.0% idle CPU)**:
   - Older Zfan versions polled `kern.cpufreq` (`50 ms` kernel `IODelay`) and `kern.cpupower` (`100 ms` kernel `IODelay`) every 2s even when the popover was closed, causing ~21% idle CPU spikes. Zfan 3.1.1 skips slow MSR/NVRM polls whenever the panel is hidden (**`0.0%`** idle CPU verified).

---

## One-Click Self-Check & Auto-Fix

Run the built-in health check (no root required) to verify every item above:

```bash
bash installer/macos/omen-8f06-assistant.sh --check
```

Or double-click **`installer/macos/一键部署与系统完善（双击运行）.command`** and choose **「🩺 仅一键排障修复」** to automatically clean `nvrm610.conf` pitfalls and disable Dock magnification.

### Golden Verified `boot-args` (macOS 26.7.3, Fixed 240Hz, Flicker-Free)

```text
debug=0x100 keepsyms=1 -amfipassbeta -vi2c-force-polling revpatch=sbvmm,cpuname nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 gfxrst=4 nvrmacpibl=1 mtkfe=native mtknativeif=1 nvfbhidpi=1 nvfbhdr=1 nvfbdsr=1 mtkawdl=1
```

---

<a id="简体中文"></a>

# macOS 系统动画掉帧、240Hz 真高刷与界面闪烁排障实战指南

> **经验整理与作者**：[@xiaoyizpast](https://github.com/xiaoyizpast)（MIT License）  
> **实测平台**：HP HyperX OMEN PRO 16（主板 `8F06`）· AMD Ryzen 9 9955HX · NVIDIA RTX 5060 Laptop · NullMoth **3.4.1** · macOS **26.7.3（`25G342`）** · 内置 `2560×1600@240Hz` eDP 屏（`06af:8fae`）

本文完整记录我们在 HP OMEN 16（`8F06`）+ NullMoth 3.4.1 上排查并彻底根治 **系统动画掉帧、假 240Hz、Dock 卡顿、台前调度掉帧、全局掉帧及 Electron 界面闪烁** 的全部实机数据与处理方法——**全程保留 macOS 26 原生毛玻璃（Liquid Glass），无需开启「降低透明度」**。

---

## 核心速查：五大掉帧 / 闪烁元凶与根治方案

| # | 现象 | 真正根因 | 实测有效根治方案 |
|---|---|---|---|
| **1** | 设置标称 `240Hz`，肉眼手感只有 `60Hz` | `nvrm610.conf` 开启了同步锁帧标志（`NVMTL_ASYNC_*=0`），实测 VSync 被锁死在 `66.6 FPS` | 还原干净默认 `nvrm610.conf` → VSync 恢复 **`225.4 FPS`**（`dt_p50 = 4.17 ms`），硬件翻转达 **`244.7 Hz`** |
| **2** | 只有 `1280×800`（太大）或原生 `2560×1600`（太小） | 内屏 EDID 默认只暴露 2× 整数 HiDPI，缺少 `nvfbdsr=1` 与 Apple Display Override | `boot-args` 开启 `nvfbhidpi=1 nvfbdsr=1` + 运行 `sudo bash tools/display-hidpi/install.sh`（推荐 `1600×1000 @ 240Hz`） |
| **3** | 鼠标滑过底部 **Dock 栏**严重掉帧 | 在 `3200×2000 @ 240Hz` 高分 Scaled HiDPI 下，Dock 放大动画高频触发图标光栅重绘 | 关闭 Dock 放大：`defaults write com.apple.dock magnification -bool false && killall Dock` |
| **4** | **台前调度（Stage Manager）/ 调度中心**动画掉帧 | 桌面静止时 GPU 降至 **P8** 极低频，0.35 秒短动画来不及拉频即结束 | 启用 NullMoth **`nvmtl-boost`**（`gpuboost=1`），配合 **Zfan 3.0.1+** 一键开关与插拔电自动联动 |
| **5** | **全局反复掉帧 + Electron（Antigravity / VS Code）界面闪烁 + Blender 启动闪退** | ① `nvrm610.conf` 开启实验性参数（尤其 `NVMTL_TILE_SHADING=1`）导致纹理暴涨（`1.28 GB` / `972` 张纹理）与空指针崩溃；② `boot-args` 开启 `nvfbvrr=1` 使内屏 VRR（60–240Hz）与 WindowServer / Chromium 合成器冲突；③ 旧版 Zfan 后台关闭面板时仍每 2 秒触发内核 `IODelay`（空闲 CPU 达 `21.2%`） | ① 还原默认干净 `nvrm610.conf` 并清空 `/Library/NullMoth/experimental`；② 从 `boot-args` **移除 `nvfbvrr=1`**（内屏锁死固定 240Hz）；③ 升级至 **Zfan 3.1.1**（后台空闲 CPU 降至 **`0.0%`**） |

---

## 逐项深度原理解析与操作步骤

### 1. 解决「假 240Hz」（实测 66.6 FPS → 225.4 FPS）

- **排查方法**：通过 Metal VSync 帧间隔采样与 `sysctl debug.nvrmfb_flip_n` 实测发现，尽管系统设置里选了 240Hz，实际合成输出仅 `66.6 FPS`。
- **原因**：`/Library/GPUBundles/nvmtl/nvrm610.conf` 中加入了同步提交参数（`NVMTL_ASYNC_*=0`），强行把命令缓冲串行等待。
- **处理**：恢复 `/Library/GPUBundles/nvmtl/nvrm610.conf` 为 NullMoth 3.4.1 **默认干净配置**，不添加同步标志。实测 VSync 帧率立即恢复 **`225.4 FPS`**（中位帧时间 `4.17 ms`），硬件翻转率 **`244.7 Hz`**。

### 2. 解锁丝滑非整数 240Hz Retina HiDPI 缩放

- **原因**：HP 8F06 内屏（`DisplayVendorID 0x6af / DisplayProductID 0x8fae`）EDID 含 DisplayID v2.0 `2560×1600@240Hz`（`pclk = 1175.04 MHz`），但未开启 `nvfbdsr=1` 且缺少 Display Override 时，系统仅显示 2× 整数缩放 `1280×800`。
- **处理**：
  1. 确认 `boot-args` 包含 `nvfbhidpi=1 nvfbdsr=1`。
  2. 运行一键脚本写入 Retina Display Override：
     ```bash
     sudo bash tools/display-hidpi/install.sh
     ```
  3. 重启后在「系统设置 → 显示器」选择 **`1600×1000`（逻辑，`3200×2000` 物理渲染）@ 240Hz**（同时完整开放 `1440×900`、`1680×1050`、`1728×1080`、`1920×1200`、`2048×1280` @ 240Hz）。

### 3. 根治底部 Dock 栏掉帧

- **原因**：在高分辨率 Scaled HiDPI（`3200×2000 @ 240Hz`）下，开启 Dock 放大动画会在鼠标移动时以 240Hz 频率重绘放大的图标纹理，瞬间拉爆 WindowServer 渲染预算。
- **处理**：关闭 Dock 放大动画（`tools/display-hidpi/install.sh` 与 macOS 图形向导的一键排障均会自动执行）：
  ```bash
  defaults write com.apple.dock magnification -bool false
  killall Dock
  ```
- 关闭后底部 Dock 与窗口最小化动画立刻恢复丝滑。

### 4. 根治台前调度（Stage Manager）与调度中心短动画掉帧

- **原因**：桌面静止时 RTX 5060 / 5070 会自动降至 **P8** 低功耗频率；而台前调度、调度中心、启动台这类突发交互动画仅持续约 `0.35 秒`，GPU 还没来得及从 P8 升频，动画就已经掉完帧了。
- **处理**：
  1. 启用 NullMoth 官方 **`nvmtl-boost`** 守护进程（`/Library/NullMoth/boost/nvmtl-boost`，`gpuboost=1`）。
  2. 安装 **Zfan 3.0.1+**（推荐直接安装 Releases 中的 `Zfan-3.1.1-macos.dmg`）：
     - 面板右上角及右键菜单均提供 **`GPU满频` / `GPU节能`** 一键胶囊开关（免密、2 秒内生效）；
     - 默认开启 **插拔电自动联动**：插电自动开启满频保丝滑，拔电切电池自动关闭省电（双采样防抖，手动点按钮后保持直到下次插拔电源）。

### 5. 根治全局掉帧、Electron 应用界面闪烁与后台抖动

当你遇到「原本丝滑，但后来出现全局掉帧，且 Antigravity / VS Code / Chrome 等 Electron 应用界面伴有闪烁」时，按以下 4 步一次性根治：

1. **彻底清除 `nvrm610.conf` 中的实验性 Blackwell Metal 参数**：
   - 删除 `/Library/GPUBundles/nvmtl/nvrm610.conf` 中的 `NVMTL_TILE_SHADING=1`、`NVMTL_GPU_ICB=1`、`NVK_HWRT_QUERY=1`、`NVMTL_GAME_GPU_PRIORITY=1`，并清空 `/Library/NullMoth/experimental`。
   - 实机定位证实：`NVMTL_TILE_SHADING=1` 直接导致 Electron 单进程纹理暴涨至 `1.28 GB`（`972` 张纹理）引发界面闪烁，并同时导致 Blender 在 `MTLShader::bake_current_pipeline_state` 启动即空指针闪退。
2. **从 `boot-args` 中移除 `nvfbvrr=1`（锁死内屏固定 240Hz）**：
   - HP 8F06 内屏声明了 DisplayID `0x25` VRR（`60–240Hz`）；开启 `nvfbvrr=1` 后，macOS WindowServer 与 Chromium/Electron GPU 合成器会反复触发动态降频/升频抖动，引发全局掉帧与画面闪烁。
   - 在 OpenCore `config.plist` 的 `boot-args`（确保 `NVRAM → Delete` 已登记 `boot-args`）中**去掉 `nvfbvrr=1`**，保留固定 240Hz 输出。
3. **外接显示器不要使用硬件镜像模式**：
   - 混搭内屏与外接高刷屏（如 1080p@300Hz）时，请务必使用**扩展显示**模式，硬件镜像会拖垮刷新率与帧步调。
4. **升级 Zfan 至 3.1.1（消除后台 CPU 抖动）**：
   - 旧版 Zfan 在菜单栏面板关闭状态下仍每 2 秒读取 `kern.cpufreq`（50ms 内核 `IODelay` 忙等）与 `kern.cpupower`（100ms 内核 `IODelay` 忙等），导致后台空闲 CPU 占用约 `21.2%`。
   - 升级 **Zfan 3.1.1** 后，面板收起时自动跳过慢速内核采样，实测后台空闲 CPU 降至 **`0.0%`**。

---

## 一键自动体检与排障

无需 root 即可随时检查本机是否踩中以上任何雷区：

```bash
bash installer/macos/omen-8f06-assistant.sh --check
```

或在访达中直接双击 **`installer/macos/一键部署与系统完善（双击运行）.command`**，选择 **「🩺 仅一键排障修复」**，即可一键清理 `nvrm610.conf` 高危参数并关闭 Dock 放大动画。

### 实测最丝滑黄金 `boot-args`（macOS 26.7.3 · 固定 240Hz · 零闪烁）

```text
debug=0x100 keepsyms=1 -amfipassbeta -vi2c-force-polling revpatch=sbvmm,cpuname nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 gfxrst=4 nvrmacpibl=1 mtkfe=native mtknativeif=1 nvfbhidpi=1 nvfbhdr=1 nvfbdsr=1 mtkawdl=1
```
