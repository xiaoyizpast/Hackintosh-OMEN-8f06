[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Enumerate Actual macOS Display Modes (Including HiDPI)

macOS System Settings can be ambiguous about which resolutions are true 2× HiDPI vs 1× low-resolution modes. This tiny CoreGraphics utility prints every display mode exposed by the OS and highlights modes where `pixelWidth > logicalWidth` (HiDPI).

```bash
clang -O2 -o modes modes.c -framework CoreGraphics -framework CoreFoundation
./modes
```

Example output on a `2560×1600` panel (before installing `tools/display-hidpi/`):

```text
Total modes: 36
  HiDPI 1280x800 (pixels 2560x1600)
  HiDPI 1024x640 (pixels 2048x1280)
  HiDPI 800x600 (pixels 1600x1200)
  HiDPI 800x500 (pixels 1600x1000)
HiDPI count: 9
```

> To unlock non-integer scaled Retina HiDPI modes (`1440×900`, `1600×1000`, `1680×1050`, `1728×1080`, `1920×1200`, `2048×1280` @ 240Hz), see [`tools/display-hidpi/README.md`](../display-hidpi/README.md).

---

<a id="简体中文"></a>

# 列出系统实际提供的显示模式（含 HiDPI）

macOS 的「显示器」列表容易误解：带「（低分辨率）」的是 1× 缩放，不带的才是 HiDPI。
这个小工具直接问 CoreGraphics 要完整模式列表，并标出 `像素宽 > 逻辑宽` 的 HiDPI 项。

```bash
clang -O2 -o modes modes.c -framework CoreGraphics -framework CoreFoundation
./modes
```

输出示例（2560×1600 面板，未安装 `tools/display-hidpi/` 前）：

```
总模式: 36
  HiDPI 1280x800 (像素 2560x1600)
  HiDPI 1024x640 (像素 2048x1280)
  HiDPI 800x600 (像素 1600x1200)
  HiDPI 800x500 (像素 1600x1000)
HiDPI 数量: 9
```

> 如需解锁 `1440×900`..`2048×1280` @ 240Hz 非整数倍 Retina HiDPI 缩放，请参阅 [`tools/display-hidpi/README.md`](../display-hidpi/README.md)。
