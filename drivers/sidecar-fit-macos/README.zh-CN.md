# sidecar-fit-macos

一个面向黑苹果 macOS（在 macOS 26 Tahoe + NullMoth NVIDIA 驱动下实测验证）的轻量级无界面 AppKit 守护程序：自动保持 **Apple Sidecar（随航）** 虚拟屏处于原生 HiDPI 比例，完整支持 **全屏 / 边栏 / 触控栏 / 边栏+触控栏** 四种布局，并自动解除 `WindowServer` 虚拟屏重配死锁。

[English](README.md)

---

## 1. 解决什么问题

在 macOS 26 + NullMoth（`NVRM`/`NVAccel`）环境下，即使 AWDL 无线链路和视频编码（`SidecarFix-NV` / `SidecarFix-Xe`）都完全正常，随航扩展屏在建立或切换布局时仍常触发两个 `WindowServer` 虚拟屏缺陷（日志可见 `Can't run fallback without surface` 与 `Display 0x... has 1x1 bounds`）：

1. **退回 16:9 黑边比例（`2560×1440 @ 1x`）**：  
   连接随航或开启「显示触控栏」/「显示边栏」时，`SidecarDisplayAgent` 已通过 `applyProxyModes` 注册了精确的当前布局分辨率（例如 12.9" iPad Pro 对应的 `1366×1024@2x`、`1366×946@2x`、`1302×1024@2x`、`1288×946@2x`），但 `WindowServer` 匹配缓存失败，将虚拟屏回退成非 HiDPI 的 `2560×1440 @ 1.0x`，导致 4:3 iPad 上下留出巨大黑边且画面模糊。
2. **开启边栏/就地切换时永久模糊卡死（`1x1 bounds` 挂起）**：  
   `SidecarDisplayAgent` 切换布局时会先调用 `Begin Virtual Display Fade` 把 iPad 画面糊掉，并在约 340 ms 内销毁并复用同一个虚拟屏 ID。此时 `WindowServer` 卡在 `1x1 bounds` 并静默结束重配，**不发出 `CGXDisplaysDidReconfigure`**，导致 `SidecarDisplayAgent` 永远等不到回调、永不调用 `End Virtual Display Fade`，画面一直停在毛玻璃模糊状态（只看得到边栏图标，看不到桌面）。

## 2. 工作原理

`sidecar-fit` 以无界面 AppKit 后台代理运行（`NSApplication.shared` + `.prohibited`，无 Dock 图标、无菜单栏、空闲 CPU 占用近乎 0%）：

- **准确识别随航虚拟屏**：按 Apple 虚拟屏真实硬件 ID（`vendor = 0x6161706c 'aapl'`、`model = 0x69506164 'iPad'`，兼容旧版 `0x610/0x1008` 与常见 iPad 像素尺寸）识别，不会误碰物理外接显示器。
- **动态适配四种布局与任意 iPad**：读取虚拟屏自身的 `CGDisplayCopyAllDisplayModes`，自动选取非 `2560×1440` 回退项的最大面积 HiDPI 模式——全屏、边栏、触控栏、边栏+触控栏全部原生适配，无需硬编码分辨率。
- **事件驱动 + 1 秒看门狗双保险**：
  - 监听 `NSApplication.didChangeScreenParametersNotification` 与 `CGDisplayRegisterReconfigurationCallback`，命中 `2560×1440 @ 1x` 回退时约 `0.35 s` 内自动拉回原生 HiDPI；
  - 主线程 RunLoop 每秒轻量巡检 `CGDisplayBounds`，发现 `< 100×100`（`1x1 bounds` 死锁）时主动调用 `CGCompleteDisplayConfiguration`（必要时经 `1x → 2x` 触发完整重配），让 `WindowServer` 补发 `CGXDisplaysDidReconfigure`，约 1 秒内自动解除模糊层。
- **完整泵送 SkyLight 事件循环**：基于 `AppKit` 主线程运行，确保 `WindowServer` 的 `kCGSDisplayWillReconfigure` 同步通知零超时回复，且每次布局切换后进程内显示模式缓存都会实时刷新。
- **尊重镜像模式**：随航处于镜像主屏模式时自动跳过，不干涉用户选择。

> **边界说明**：本项目只负责**虚拟屏分辨率与 `WindowServer` 模糊卡死自愈**。NVIDIA 硬件 HEVC 编码请配合上游 [KSLengYu 的 `SidecarFix-NV`](https://github.com/KSLengYu)（Apache-2.0）；连续互通相机能力位修复见 [Game-5040/continuity-camera-caps](https://github.com/Game-5040/continuity-camera-caps)。

## 3. 安装（免 `sudo`、免重启）

```bash
chmod +x src/install.sh
./src/install.sh            # 从源码编译（无 swiftc 时使用预编译二进制）并启用 LaunchAgent
./src/install.sh status     # 查看守护 PID、当前显示器状态与最近日志
./src/install.sh uninstall  # 停止守护并彻底卸载
```

安装路径（全部位于当前用户目录，不碰系统分区）：

| 路径 | 作用 |
|---|---|
| `~/Library/DSH/sidecar-fit` | 可执行程序 |
| `~/Library/LaunchAgents/com.dsh.sidecar-fit.plist` | 登录后自启的常驻守护（`--watch`） |
| `~/Library/DSH/sidecar-fit.log` | 自动修复日志 |

## 4. 命令行用法

```bash
sidecar-fit --list    # 列出所有在线显示器、bounds 与 Sidecar 模式列表
sidecar-fit --apply   # 单次检测并修复（打印结果）
sidecar-fit --auto    # 单次静默修复（检测到 --watch 常驻守护时自动让路）
sidecar-fit --watch   # 前台运行 AppKit 无界面监听守护
```

实机日志示例（iPad Pro 12.9" · macOS 26.7.3 · NullMoth 3.4.1，连续 5 次切换全部秒级恢复）：

```text
2026-12-14 19:09:32 WATCH: started (AppKit faceless, pid=11482)
2026-12-14 19:09:54 FIXED: Sidecar 0x3f0041 1x1(px 1x1, bounds 1x1) -> 1366x1024 HiDPI (px 2732x2048, bounds 1366x1024)
2026-12-14 19:10:23 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1302x1024 HiDPI (px 2604x2048, bounds 1302x1024)
2026-12-14 19:10:38 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1288x946 HiDPI (px 2576x1892, bounds 1288x946)
2026-12-14 19:11:10 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1366x946 HiDPI (px 2732x1892, bounds 1366x946)
2026-12-14 19:11:18 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1366x1024 HiDPI (px 2732x2048, bounds 1366x1024)
```

## 5. 目录结构

```text
src/sidecar-fit.swift   Swift / AppKit / CoreGraphics 源码
src/install.sh          安装 / 状态 / 卸载脚本（免 sudo、免重启）
bin/sidecar-fit         预编译 x86_64 二进制（ad-hoc 签名，macOS 26.7.3 构建）
LICENSE                 MIT 协议
```

## 开源协议

MIT — 见 [LICENSE](LICENSE)。
