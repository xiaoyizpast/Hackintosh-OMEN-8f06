[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Continuity Camera Capability Shim

A userspace patch that turns on **Continuity Camera** on macOS 26 on a Hackintosh
(no T2, not Apple silicon) — for machines where the iPhone already shows up as a camera
but the video never starts.

> **TL;DR** — `VCHardwareSettingsMac` reports the remote-camera capability bits as 0 on
> non-Apple hardware, so AVConference cannot negotiate the remote camera
> (`AVCMediaStreamNegotiatorSettings mode=3` fails with `32033`). This shim swizzles five
> getters to `YES` inside `ContinuityCaptureAgent` and `avconferenced`; the system then
> builds its own `VCVideoRuleCollectionsRemoteCameraMac` and the stream negotiates.
> QuickTime, Photo Booth and FaceTime work over both USB and AWDL.
> No kext, no SIP change for the shim itself; it needs AMFI relaxed, which a typical
> OpenCore setup already has.

[中文说明](README.zh-CN.md)

---

## 1. Symptom

- The iPhone is listed under "Continuity Camera", selecting it turns the iPhone's green
  camera indicator on, but on the Mac:
  - QuickTime → New Movie Recording → black preview, and the recorded file is a second of black;
  - Photo Booth → black;
  - FaceTime → "**No Video**: FaceTime has not received any video from a connected camera".
- In the system log (`log show --predicate 'eventMessage CONTAINS "32033"'`):

```
StartStream Failed to get AVCNegotiator error Domain=GKVoiceChatServiceErrorDomain Code=32033
    UserInfo={NSErrorUserInfoReturnCode=0, NSErrorUserInfoDetailedError=7}
[CRITICAL] -[AVCMediaStreamNegotiator initWithOffer:options:error:]:
    Failed to init AVCMediaStreamNegotiatorSettings for mode=3
start stream failed error Error Domain=ContinuityCapture Code=-536870186
```

`mode=3` is the video entity of Continuity Camera (`mode 4 = RemoteMic`,
`mode 5 = screen HEVC`). `32033` is AVConference failing to negotiate;
`-536870186` (`0xE00002D6`) is the outer 10-second timeout.

## 2. Root cause

`VCHardwareSettingsMac` reports these bits as 0 on this machine:

```
isRemoteCameraSenderSupported = 0
canDoHEVC                    = 0
canDoHiDefEncoding           = 0
isGVAEncoderAvailable        = 0
supports1080pEncoding        = 0
```

As a result `+[VCVideoRuleCollectionsRemoteCameraMac sharedInstance]` returns nil,
`AVCMediaStreamNegotiatorSettingsRemoteCamera` fails to initialise
("no _videoRuleCollections is created") and the negotiation layer refuses the stream before
any media is sent.

A real Mac (including the `MacBookPro16,4` this was checked against) reports 1 for those
bits, which is why the same network and the same encoder work on genuine hardware. **This is
not an AWDL, LLW or Wi-Fi driver problem** — the wired USB connection fails exactly the same
way, which is the control experiment.

## 3. What the patch does

It injects a small dylib into the userspace processes and swizzles five getters to `YES`,
letting the system build its own rule collections rather than faking a rule table:

```
isRemoteCameraSenderSupported / canDoHEVC / canDoHiDefEncoding /
isGVAEncoderAvailable / supports1080pEncoding  ->  YES
```

Two details matter:

1. **Install synchronously in the constructor.** Doing it in `dispatch_after` — even 1.2 s —
   misses AVConference's capability query, and the symptom stays "shim installed but still
   `32033`".
2. **Two processes have to be injected:**
   - `ContinuityCaptureAgent` — negotiation and the CMIO provider for QuickTime, Photo Booth
     and most apps;
   - `avconferenced` — capture for FaceTime calls (`VCVideoCaptureServer`). It is often
     already running before the environment is set, which produces the classic "QuickTime
     works, FaceTime has no video and the phone shows no green dot"; `killall avconferenced`
     makes launchd restart it with the environment.

## 4. Install

```bash
cd src
./install.sh            # build + LaunchAgent + effective immediately
./install.sh status     # dylib / env / both processes carrying the shim
./install.sh uninstall  # remove everything
```

What the installer writes:

| Path | Content |
|---|---|
| `~/Library/DSH/caps.dylib` | the built injection library |
| `~/Library/DSH/camera-caps-guard.sh` | self-healing guard (at login and every 20 s) |
| `~/Library/LaunchAgents/com.dsh.camera-caps.plist` | LaunchAgent |

The guard runs `launchctl setenv DYLD_INSERT_LIBRARIES`, checks whether
`ContinuityCaptureAgent` and `avconferenced` actually loaded `caps.dylib`, and kills the ones
that did not so launchd restarts them with the new environment.

**No sudo:** the dylib and the plist live in your home directory.

## 5. Verify

1. QuickTime → File → New Movie Recording → choose the iPhone camera: live preview, and a
   few seconds of recording plays back.
2. A FaceTime call with the iPhone as camera: the iPhone shows its green indicator and the
   other side sees video.
3. From a terminal:

```bash
lsof -p "$(pgrep -x ContinuityCaptureAgent)" | grep caps.dylib
lsof -p "$(pgrep -x avconferenced)"          | grep caps.dylib
```

4. Reboot and check again — the guard should re-inject by itself.

`./install.sh status` prints the same checks in one line each.

## 6. Compatibility and requirements

- Tested on: macOS 26.7.3 (25G342), AMD Ryzen 9 9955HX + RTX 5070 Laptop (NullMoth/NVMTL),
  iPhone 12 mini (iOS 27.2), over both Wi-Fi (AWDL/LLW) and USB.
- Requires **AMFI relaxed** (OpenCore `boot-args`: `amfi_get_out_of_my_way=0x1 amfi=0x80`);
  without it, signed processes will not accept `DYLD_INSERT_LIBRARIES`. SIP state was not
  tested separately.
- Fits machines where the camera enumerates but negotiation fails. If the device never
  appears at all, look at Bluetooth LE / AWDL and `ContinuityCaptureAgent` first — this shim
  does nothing for that.
- A real Mac, or a machine whose capability bits already read 1, does **not** need this.

## 7. Risks

- This fabricates a capability claim: the system will believe `canDoHEVC=1` and friends. For
  Continuity Camera the Mac only **decodes** (the iPhone encodes), and no side effect was
  observed. If some app consequently takes a hardware HEVC encode path and trips over an
  NVIDIA/AMD driver issue, uninstall and it is gone.
- The guard may kill `avconferenced` once early after login if it started before the
  environment was set. Do not run the guard by hand in the middle of a call.
- After a macOS update, re-run `./install.sh` and re-verify: private class and method names
  can change.
- This only fixes "negotiation refused". It does not improve AWDL/LLW link quality; stutter
  or dropouts over Wi-Fi are a different problem.

## 8. Troubleshooting

| Symptom | Check |
| --- | --- |
| still `32033` | `install.sh status`: is the env set, does `ContinuityCaptureAgent` carry `caps.dylib`, is the constructor synchronous |
| QuickTime works, FaceTime does not | `avconferenced` was not injected: `killall avconferenced`, then confirm it comes back with the shim |
| gone after reboot | `launchctl list \| grep camera-caps`; `~/Library/DSH/camera-caps.log` |
| back to stock | `./install.sh uninstall` |

## 9. Files

```
src/caps.m                     injection library source (swizzles five capability bits)
src/install.sh                 install / status / uninstall
src/camera-caps-guard.sh       self-healing guard (agent + avconferenced)
src/com.dsh.camera-caps.plist  LaunchAgent template
bin/caps.dylib                 prebuilt library (x86_64, ad-hoc signed, built on macOS 26.7.3)
LICENSE                        MIT
```

> `bin/caps.dylib` exists for machines without Xcode Command Line Tools and for anyone who
> wants to compare binaries; `install.sh` rebuilds from `src/caps.m` by default. The prebuilt
> file is **x86_64**, the common Hackintosh platform.

## License

MIT — see [LICENSE](LICENSE).

---

<a id="简体中文"></a>

# Continuity Camera Capability Shim


让黑苹果（无 T2 / 非 Apple Silicon）在 macOS 26 上启用 **连续互通相机（Continuity Camera）** 的用户态补丁。适用于 iPhone 已被识别为相机、但视频永远出不来的机器。

> **TL;DR** — On hackintoshes where `VCHardwareSettingsMac` reports the remote-camera
> capability bits as 0, AVConference cannot negotiate the remote camera
> (`AVCMediaStreamNegotiatorSettings mode=3` fails). This shim swizzles those five
> getters to `YES` inside `ContinuityCaptureAgent` and `avconferenced`.
> QuickTime and FaceTime then work over both USB and AWDL. No kext, no SIP change
> for the shim itself; needs AMFI relaxed (typical OpenCore hackintosh setup).

---

## 1. 现象

- iPhone 出现在「连续互通相机」设备列表里，选中后 **iPhone 亮绿点**，但 Mac 上：
  - QuickTime「新建录影」黑屏 / 录出来 1 秒黑屏；
  - Photo Booth 黑屏；
  - FaceTime 通话提示「**无视频**：FaceTime 通话尚未从连接的相机接收任何视频」。
- 系统日志（`log show --predicate 'eventMessage CONTAINS "32033"'`）：

```
StartStream Failed to get AVCNegotiator error Domain=GKVoiceChatServiceErrorDomain Code=32033
    UserInfo={NSErrorUserInfoReturnCode=0, NSErrorUserInfoDetailedError=7}
[CRITICAL] -[AVCMediaStreamNegotiator initWithOffer:options:error:]:
    Failed to init AVCMediaStreamNegotiatorSettings for mode=3
start stream failed error Error Domain=ContinuityCapture Code=-536870186
```

`mode=3` 是连续互通相机的视频实体（`mode 4 = RemoteMic`，`mode 5 = screen HEVC`）。`32033` 是 AVConference 的协商失败；`-536870186`（`0xE00002D6`）是外层 10 秒超时。

## 2. 根因

`VCHardwareSettingsMac` 在本机上报远程相机能力位为 0：

```
isRemoteCameraSenderSupported = 0
canDoHEVC                    = 0
canDoHiDefEncoding           = 0
isGVAEncoderAvailable        = 0
supports1080pEncoding        = 0
```

于是 `+[VCVideoRuleCollectionsRemoteCameraMac sharedInstance]` 返回 nil，`AVCMediaStreamNegotiatorSettingsRemoteCamera` 初始化失败（"no _videoRuleCollections is created"），协商层直接拒绝，视频流根本不会启动。

真 Mac（含作者那台 `MacBookPro16,4`）上这些位为 1，所以同样的驱动/网络在真机上正常——**不是 AWDL、不是 LLW、也不是 MT7925 驱动的问题**。有线连接同样失败，可以作为佐证。

## 3. 解决方式

在用户态注入一个小 dylib，把 5 个 getter swizzle 成 `YES`，让系统自己构建 `VCVideoRuleCollectionsRemoteCameraMac`（不伪造规则表）：

```
isRemoteCameraSenderSupported / canDoHEVC / canDoHiDefEncoding /
isGVAEncoderAvailable / supports1080pEncoding  ->  YES
```

两个关键细节：

1. **必须在构造函数里同步安装**。放在 `dispatch_after`（哪怕 1.2 秒）里会赶不上 AVConference 的能力查询，表现为“补丁装了但还是 32033”。
2. **要注入两个进程**：
   - `ContinuityCaptureAgent`：负责连续互通相机的协商与 CMIO provider（QuickTime / Photo Booth / 大多数 App）；
   - `avconferenced`：FaceTime 通话的采集（`VCVideoCaptureServer`）。它常常在注入环境设置之前就启动了，所以会「QuickTime 能用、FaceTime 没视频、手机不亮绿点」——`killall avconferenced` 让它带环境重拉即可。

## 4. 安装

```bash
cd src
./install.sh            # 编译 + 安装 LaunchAgent + 立即生效
./install.sh status     # 查看 dylib / env / 两个进程是否都带 shim
./install.sh uninstall  # 完全撤销
```

安装脚本做的事：

| 位置 | 内容 |
| --- | --- |
| `~/Library/DSH/caps.dylib` | 编译出的注入库 |
| `~/Library/DSH/camera-caps-guard.sh` | 自愈脚本（登录时 + 每 20 秒） |
| `~/Library/LaunchAgents/com.dsh.camera-caps.plist` | LaunchAgent |

守卫脚本会 `launchctl setenv DYLD_INSERT_LIBRARIES`，并检查 `ContinuityCaptureAgent` / `avconferenced` 是否加载了 `caps.dylib`，没加载就杀掉让 launchd 带新环境重拉。

**不需要 sudo**；dylib 与 plist 都在用户目录。

## 5. 验证

1. 打开 QuickTime → 文件 → 新建录影 → 摄像头选「iPhone 的相机」：应看到实时画面，录几秒回放有内容。
2. FaceTime 打一通电话：摄像头选 iPhone，iPhone 亮绿点，对方能看到画面。
3. 命令行确认：

```bash
lsof -p "$(pgrep -x ContinuityCaptureAgent)" | grep caps.dylib
lsof -p "$(pgrep -x avconferenced)"        | grep caps.dylib
```

4. 重启后再验一次（守卫应自动完成注入）。

## 6. 兼容性与前提

- 实测：macOS 26.7.3（25G342），AMD Ryzen 9 9955HX + RTX 5070 Laptop（NullMoth/NVMTL），iPhone 12 mini（iOS 27.2）；无线（AWDL/LLW）与 USB 直连均可用。
- 需要 **AMFI 放宽**（OpenCore `boot-args`：`amfi_get_out_of_my_way=0x1 amfi=0x80`），否则带签名进程不会接受 `DYLD_INSERT_LIBRARIES`。SIP 状态未单独验证。
- 适用于「相机枚举正常、协商失败」的机器；如果连设备都不出现，先检查 BLE/AWDL 与 `ContinuityCaptureAgent`（见 `docs/连续互通-AWDL改动记录.md`）。
- 真 Mac / 能力位本来就是 1 的机器 **不需要** 这个补丁。

## 7. 风险与注意

- 这是伪造能力声明：系统会相信 `canDoHEVC=1` 等。对连续互通相机，Mac 只做 **解码**（iPhone 编码），实测无副作用；但如果某些 App 因此改走硬件 HEVC 编码路径，可能遇到与 NVIDIA/AMD 驱动相关的问题，卸载即可恢复。
- 守卫在登录早期可能杀掉一次 `avconferenced`（如果它先于注入启动）。不要在通话中手动执行守卫。
- macOS 升级后建议重跑 `./install.sh` 并复验（私有类名/符号可能变化）。
- 本补丁只解决「协商被拒」，不改变 AWDL/LLW 链路质量；无线下的卡顿/断连属于另一类问题。

## 8. 故障排查

| 现象 | 检查 |
| --- | --- |
| 仍报 32033 | `install.sh status` 看 env 是否设置、`ContinuityCaptureAgent` 是否带 `caps.dylib`；确认构造函数是同步执行 |
| QuickTime 好了、FaceTime 不行 | `avconferenced` 没注入：`killall avconferenced`，再看日志确认它重拉后带 shim |
| 重启后失效 | `launchctl list \| grep camera-caps`；`~/Library/DSH/camera-caps.log` |
| 完全恢复原状 | `./install.sh uninstall` |

## 9. 文件

```
src/caps.m                    注入库源码（swizzle 5 个能力位）
src/install.sh                安装 / 状态 / 卸载
src/camera-caps-guard.sh      自愈守卫（agent + avconferenced）
src/com.dsh.camera-caps.plist LaunchAgent 模板
bin/caps.dylib                预编译库（x86_64，可直接用；macOS 26.7.3 上编译）
LICENSE                       MIT
```

> `bin/caps.dylib` 只是方便没有装 Xcode CLT 的机器 / 想直接对比二进制的人；
> `install.sh` 默认会从 `src/caps.m` 重新编译。该预编译文件是 **x86_64**（黑苹果常见平台）。

相关记录：`docs/连续互通-AWDL改动记录.md`（第 24 节及 24.1）、`STATE.md`。
