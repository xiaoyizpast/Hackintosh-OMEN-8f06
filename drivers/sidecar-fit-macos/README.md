# sidecar-fit-macos

A lightweight faceless AppKit daemon for macOS (tested on macOS 26 Tahoe + NullMoth NVIDIA driver) that keeps **Apple Sidecar** virtual displays at their native HiDPI layout across **Full Screen, Sidebar, Touch Bar, and Sidebar + Touch Bar** modes — and automatically recovers from two `WindowServer` virtual-display reconfiguration bugs.

[中文说明](README.zh-CN.md)

---

## 1. Problems Solved

On macOS 26 Hackintosh setups with NullMoth `NVRM`/`NVAccel` (where `WindowServer` logs `Can't run fallback without surface` and `CGSDisplayStateIsValid: Display 0x... has 1x1 bounds` during `CGVirtualDisplay` creation), Sidecar extended displays hit two distinct UI bugs even when video encoding (`SidecarFix-NV` / `SidecarFix-Xe`) and AWDL are completely healthy:

1. **16:9 letterboxed fallback (`2560×1440 @ 1x`)**:  
   When connecting Sidecar or toggling **Show Touch Bar** / **Show Sidebar**, `SidecarDisplayAgent` registers the exact active iPad layout mode via `applyProxyModes` (e.g. `1366×1024@2x`, `1366×946@2x`, `1302×1024@2x`, `1288×946@2x` on 12.9" iPad Pro), but `WindowServer` fails to match the new layout against saved preferences and drops the virtual display to `2560×1440 @ 1.0x`, leaving thick black bars on top and bottom.
2. **Permanent blur lock (`1x1 bounds` hang)**:  
   During in-place layout toggles (especially **Show Sidebar**), `SidecarDisplayAgent` starts `Begin Virtual Display Fade` (blurring the iPad screen) and destroys/recreates the virtual display ID within ~340 ms. `WindowServer` gets stuck with `1x1 bounds` and silently exits `Reconfiguration finished` **without** posting `CGXDisplaysDidReconfigure`. Because `SidecarDisplayAgent` never receives the callback, it never calls `End Virtual Display Fade` and the iPad stays blurred forever.

## 2. How It Works

`sidecar-fit` runs as a faceless background AppKit agent (`NSApplication.shared` with `.prohibited` activation policy — no Dock icon, no menu bar, ~0% idle CPU):

- **Identifies Sidecar accurately** via Apple virtual display hardware IDs (`vendor = 0x6161706c 'aapl'`, `model = 0x69506164 'iPad'`, plus legacy `0x610/0x1008` and known iPad pixel sizes).
- **Dynamic layout selection**: inspects `CGDisplayCopyAllDisplayModes` on the active virtual display and selects the largest-area HiDPI mode (excluding WindowServer's generic `2560×1440` fallback). Works automatically across all four layouts (`Full Screen`, `Sidebar`, `Touch Bar`, `Sidebar + Touch Bar`) and any iPad model without hardcoding resolutions.
- **Dual-trigger recovery**:
  - Reacts immediately to `NSApplication.didChangeScreenParametersNotification` and `CGDisplayRegisterReconfigurationCallback` (catches `2560×1440 @ 1x` fallbacks in ~0.35 s).
  - Runs a lightweight 1-second main-RunLoop watchdog checking `CGDisplayBounds(d)` for `< 100×100` (`1x1 bounds`), forcing `CGCompleteDisplayConfiguration` (with a `1x → 2x` bounce if needed) so `WindowServer` posts `CGXDisplaysDidReconfigure` and `SidecarDisplayAgent` clears the blur overlay in ~1 s.
- **Pumps SkyLight cleanly**: using `AppKit`'s main event loop ensures `WindowServer`'s synchronous `kCGSDisplayWillReconfigure` notifications get instant replies (zero 250 ms timeouts) and CoreGraphics display caches refresh on every layout toggle.
- **Skips mirrored mode**: if Sidecar is intentionally mirroring the main display, `sidecar-fit` leaves it untouched.

> **Note on scope**: `sidecar-fit` fixes **display geometry and WindowServer virtual-display hangs only**. For hardware HEVC encoding on NVIDIA Hackintosh, use it alongside [KSLengYu's `SidecarFix-NV`](https://github.com/KSLengYu) (Apache-2.0); for Continuity Camera capability negotiation, see [Game-5040/continuity-camera-caps](https://github.com/Game-5040/continuity-camera-caps).

## 3. Install (No `sudo`, No Reboot)

```bash
chmod +x src/install.sh
./src/install.sh            # build from source (or copy prebuilt bin) + load LaunchAgent
./src/install.sh status     # check daemon PID, active displays, and recent log
./src/install.sh uninstall  # stop daemon and remove installed files
```

Installed files (all inside `~`):

| Path | Purpose |
|---|---|
| `~/Library/DSH/sidecar-fit` | Compiled binary |
| `~/Library/LaunchAgents/com.dsh.sidecar-fit.plist` | Login LaunchAgent (`--watch`) |
| `~/Library/DSH/sidecar-fit.log` | Timestamped recovery log |

## 4. Manual CLI Usage

```bash
sidecar-fit --list    # list all online displays, bounds, and Sidecar modes
sidecar-fit --apply   # one-shot fix with output
sidecar-fit --auto    # one-shot silent fix (auto-skips when --watch daemon is running)
sidecar-fit --watch   # run faceless AppKit watcher in foreground
```

Example log from live verification on iPad Pro 12.9" + macOS 26.7.3 + NullMoth 3.4.1:

```text
2026-12-14 19:09:32 WATCH: started (AppKit faceless, pid=11482)
2026-12-14 19:09:54 FIXED: Sidecar 0x3f0041 1x1(px 1x1, bounds 1x1) -> 1366x1024 HiDPI (px 2732x2048, bounds 1366x1024)
2026-12-14 19:10:23 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1302x1024 HiDPI (px 2604x2048, bounds 1302x1024)
2026-12-14 19:10:38 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1288x946 HiDPI (px 2576x1892, bounds 1288x946)
2026-12-14 19:11:10 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1366x946 HiDPI (px 2732x1892, bounds 1366x946)
2026-12-14 19:11:18 FIXED: Sidecar 0x3f0041 2560x1440(px 2560x1440, bounds 2560x1440) -> 1366x1024 HiDPI (px 2732x2048, bounds 1366x1024)
```

## 5. Files

```text
src/sidecar-fit.swift   Swift/AppKit/CoreGraphics source
src/install.sh          install / status / uninstall (no sudo, no reboot)
bin/sidecar-fit         prebuilt x86_64 binary (ad-hoc signed, built on macOS 26.7.3)
LICENSE                 MIT
```

## License

MIT — see [LICENSE](LICENSE).
