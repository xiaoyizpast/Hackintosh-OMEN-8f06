# Continuity Camera Capability Shim

[English](README.md)

让黑苹果（无 T2 / 非 Apple Silicon）在 macOS 26 上启用 **连续互通相机（Continuity Camera）** 的用户态补丁。适用于 iPhone 已被识别为相机、但视频永远出不来的机器。

> **TL;DR** — 在 `VCHardwareSettingsMac` 把远程相机能力位报成 0 的黑苹果上，AVConference 无法协商远程相机（`mode=3` 报 `32033`）。本垫片**仅在白名单进程**（`ContinuityCaptureAgent` / `avconferenced` / `SidecarDisplayAgent`）内将 5 个能力位 swizzle 为 `YES`，其余 GUI 进程直接返回不污染。QuickTime、Photo Booth、FaceTime、**人像/影室光特效**与**无线桌上视角**在 USB 和 AWDL 下均可正常工作；无需 kext，不碰系统分区，仅需放宽 AMFI。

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

三个关键细节：

1. **必须在构造函数里同步安装**。放在 `dispatch_after`（哪怕 1.2 秒）里会赶不上 AVConference 的能力查询，表现为“补丁装了但还是 32033”。
2. **进程白名单 + Metal 同步预热（v1.1）**：因为 `launchctl setenv DYLD_INSERT_LIBRARIES` 会作用于后续启动的所有 GUI 进程，v1.1 开头先检查 `getprogname()`，只对 `ContinuityCaptureAgent` / `avconferenced` / `SidecarDisplayAgent` 生效，其他 App 立刻返回、不再加载私有框架；同时在 `avconferenced` / `SidecarDisplayAgent` 中（非 `SIDECARFIX_ENCODER=x264` 时）同步调用 `MTLCreateSystemDefaultDevice()`，确保 NullMoth `3.4.1` 的 `NVMTLDriver` 在协商前就注册好硬件 NVENC。
3. **要注入两个相机进程**：
   - `ContinuityCaptureAgent`：负责连续互通相机的协商与 CMIO provider（QuickTime / Photo Booth / 大多数 App，以及人像/影室光特效与无线桌上视角——注意**不要**额外伪造 `usable/magic`，否则第二次切特效会冻结）；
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
- 本补丁只解决「协商被拒」，不改变 AWDL/LLW 链路质量；如果 Mac 与 iPhone 在校园网/多 AP 环境下关联到了不同 5 GHz 信道（例如 149 vs 157），无线相机可能出现轻微帧间隔抖动，改用 USB 或同驻 149 信道即可消除。
- v1.1 起按进程名白名单隔离，不再影响无关的 GUI 应用。

### 相关项目
- 随航虚拟屏 HiDPI 与 `1x1 bounds` 模糊卡死自愈守护：[Game-5040/sidecar-fit-macos](https://github.com/Game-5040/sidecar-fit-macos)
- 整机黑苹果与连续互通攻关记录：[Game-5040/hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)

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
