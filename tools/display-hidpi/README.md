[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Built-in 2560×1600@240Hz True High-Refresh & Scaled Retina HiDPI Guide

> **Author**: [@xiaoyizpast](https://github.com/xiaoyizpast) (MIT License)  
> **Tested On**: HP HyperX OMEN PRO 16 (`8F06`) · RTX 5060 Laptop · NullMoth `3.4.1` · macOS `26.7.3 (25G342)`

## Problem Solved

On HP 8F06's 16" `2560×1600@240Hz` eDP panel, macOS exposes only integer 2× HiDPI (`1280×800`, too large) or native `2560×1600` (too tiny) by default, and misconfigured display/Metal flags easily trigger 60Hz VSync lock, Dock magnification stutter, Stage Manager stutter, and Electron UI flicker.

This toolkit unlocks the complete **16:10 Retina HiDPI ladder (`1440×900`, `1600×1000`, `1680×1050`, `1728×1080`, `1920×1200`, `2048×1280` @ 240Hz)** — recommended daily sweet spot: `1600×1000` logical (`3200×2000` backing store) @ 240Hz.

## Quick Install / Uninstall

```bash
# Auto-detects panel DisplayVendorID/DisplayProductID (0x6af/0x8fae on 8F06),
# writes /Library/Displays/Contents/Resources/Overrides/, and disables Dock magnification:
sudo bash tools/display-hidpi/install.sh

# Uninstall & restore defaults:
sudo bash tools/display-hidpi/uninstall.sh
```

## Required Companion Settings

| Setting | Recommended Value | Why |
|---|---|---|
| `boot-args` (Enable) | `nvfbhidpi=1 nvfbdsr=1` | `nvfbhidpi=1` enables HiDPI; **`nvfbdsr=1` unlocks non-integer scaled backing buffers** (`3200×2000`, etc.) |
| `boot-args` (Disable) | Do **NOT** add `nvfbvrr=1` | Panel DisplayID VRR (60–240Hz) conflicts with WindowServer / Electron GPU compositors, causing global stutter & flicker; removing it locks smooth fixed 240Hz |
| `/Library/GPUBundles/nvmtl/nvrm610.conf` | **Stock NullMoth 3.4.1 defaults** | Avoid sync flags (drops 240Hz VSync to ~66 FPS) and experimental `NVMTL_TILE_SHADING=1` (causes Electron flicker & Blender crash) |
| Stage Manager smoothness | NullMoth `nvmtl-boost` (Zfan 3.0.1+ quick toggle & AC auto-switch) | Prevents P8 idle clock ramp lag during short 0.35s animations |
| Dock magnification | `magnification = false` | High-res scaled HiDPI Dock icon re-rasterization causes visible drops |

---

<a id="简体中文"></a>

# 内屏 2560×1600@240Hz 真高刷与非整数 HiDPI 缩放指南

> **方案作者**：[@xiaoyizpast](https://github.com/xiaoyizpast)（MIT License）  
> **实测机型**：HP HyperX OMEN PRO 16 (8F06) · RTX 5060 Laptop · NullMoth 3.4.1 · macOS 26.7.3 (25G342)

## 解决什么问题？

在 HP 8F06 的 16" `2560×1600@240Hz` eDP 内屏上，默认只有 2× 整数缩放（`1280×800` HiDPI，界面偏大）或原生 `2560×1600`（字体过小），且容易出现「标称 240Hz 实测 60Hz」「Dock 缩放掉帧」「台前调度动画卡顿」「Electron 应用界面闪烁」四大体验痛点。

通过本目录脚本与以下配套设置，可完整解锁 **1440×900 / 1600×1000 / 1680×1050 / 1728×1080 / 1920×1200 / 2048×1280 @ 240Hz Retina HiDPI**（推荐 `1600×1000` 逻辑 / `3200×2000` 物理渲染 @ 240Hz）：

## 一键安装与卸载

```bash
# 自动读取本机内屏 DisplayVendorID / DisplayProductID（实测 0x6af / 0x8fae）并生成 Override：
sudo bash tools/display-hidpi/install.sh

# 卸载恢复默认：
sudo bash tools/display-hidpi/uninstall.sh
```

## 关键配套参数（缺一不可）

| 配置项 | 推荐值 | 原理说明 |
|---|---|---|
| `boot-args` 开启 | `nvfbhidpi=1 nvfbdsr=1` | `nvfbhidpi=1` 开启 HiDPI；**`nvfbdsr=1` 解锁非整数倍渲染缓冲**（`3200×2000` 等） |
| `boot-args` **关闭** | 不要写 `nvfbvrr=1` | 内屏 DisplayID VRR（60–240Hz）会与 macOS WindowServer / Electron GPU 合成器冲突，导致全局掉帧与窗口闪烁；去掉后锁死原生固定 240Hz |
| `/Library/GPUBundles/nvmtl/nvrm610.conf` | **保持 NullMoth 3.4.1 默认干净配置** | 不要启用同步锁帧参数（会令 240Hz 实测退化为 ~66 FPS），也不要开启实验性 `NVMTL_TILE_SHADING=1`（会导致 Electron 闪烁及 Blender 启动崩溃） |
| 台前调度 / 桌面动画加速 | 启用 NullMoth `nvmtl-boost`（Zfan 3.0.1+ 内置一键/插拔电自动切换） | 防止桌面 0.35s 短动画期间 GPU 停留在 P8 低频导致的掉帧 |
| Dock 放大动画 | `magnification = false` | 高分 Scaled HiDPI 下高频触发图标光栅重绘会引起 Dock 掉帧 |
