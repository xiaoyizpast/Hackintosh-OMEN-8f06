# 内屏 2560×1600@240Hz 真高刷与非整数 HiDPI 缩放指南

> **方案作者**：[@xiaoyizpast](https://github.com/xiaoyizpast)（MIT License）  
> **实测机型**：HP HyperX OMEN PRO 16 (8F06) · RTX 5060 Laptop · NullMoth 3.4.1 · macOS 26.7.3 (25G342)

## 解决什么问题？

在 HP 8F06 的 16" `2560×1600@240Hz` eDP 内屏上，默认只有 2× 整数缩放（`1280×800` HiDPI，界面偏大）或原生 `2560×1600`（字体过小），且容易出现「标称 240Hz 实测 60Hz」「Dock 缩放掉帧」「台前调度动画卡顿」「Electron 应用界面闪烁」四大体验痛点。

通过本目录脚本与以下 4 项配套设置，可完整解锁 **1440×900 / 1600×1000 / 1680×1050 / 1728×1080 / 1920×1200 / 2048×1280 @ 240Hz Retina HiDPI**（推荐 `1600×1000` 逻辑 / `3200×2000` 物理渲染 @ 240Hz）：

## 一键安装

```bash
sudo bash tools/display-hidpi/install.sh
```

脚本会自动从 `ioreg` 读取当前内屏的 `DisplayVendorID` / `DisplayProductID`（实测 HP 8F06 面板为 `0x6af / 0x8fae`，也兼容同系其他 2560×1600 面板），写入 `/Library/Displays/Contents/Resources/Overrides/` 并关闭容易导致 Scaled HiDPI 掉帧的 Dock 放大动画。

如需卸载恢复默认：

```bash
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
