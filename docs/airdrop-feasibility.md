[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# AirDrop / AWDL Feasibility Analysis on Third-Party Wi-Fi Cards

> Bottom line first: **The protocol layer can be reused directly; the bottleneck is macOS's raw 802.11 frame injection capability. Porting is feasible, but takes 4–6 months of effort; in the short term, LocalSend or a Raspberry Pi bridge is recommended.**

## 1. The Problem: Missing `awdl0` Interface

This machine (MT7925 + `MtkWlanNative` 0.4.11) does not have `awdl0`:

```bash
$ ifconfig awdl0
ifconfig: interface awdl0 does not exist
```

The driver author explains in [issue #2](https://github.com/watchthelight-labs/mt7925-hackintosh-wifi-native/issues/2):

> `ifconfig awdl0` finds no interface. … The feasibility spike for AWDL on the MT7925 is **phase C of the Wi-Fi plan**.

Affected features:

| Feature | Depends on AWDL |
|---|---|
| AirDrop | ✅ |
| AirPlay Direct | ✅ |
| Sidecar (iPad secondary display) | ✅ |
| Continuity Camera | ✅ |
| Universal Control | ✅ |
| Handoff | ✅ |
| Apple Watch Unlock | ✅ |
| iPhone Mirroring | ✅ |

## 2. What Is AWDL

Apple's proprietary peer-to-peer Wi-Fi protocol (Apple Wireless Direct Link):

- Reuses the same Wi-Fi card, switching back and forth within **64 ms slots** between the "current AP channel" and "social channels (6 / 44 / 149)"
- Uses 802.11 management frames (Action frames) for broadcasting, clock synchronization, and master node election
- Transparent to the user; normal internet connectivity is unaffected

Apple's Broadcom driver builds this logic in; third-party drivers (`MtkWlan`, `itlwm`) only implement "associate to AP + transmit/receive data".

The protocol has been reverse-engineered: [One Billion Apples' Secret Sauce: Apple Wireless Direct Link](https://arxiv.org/abs/1803.09088), along with an open-source Linux implementation [OWL](https://github.com/seemoo-lab/owl).

## 3. Reference Implementation: Owly

[`t4t5/owly`](https://github.com/t4t5/owly) (formerly `omdrop-owl`, Rust, 2.9k stars) — brings AirDrop to non-Apple Wi-Fi cards on Linux, and **its #1 supported card is the MT7925**.

Architecture (6 crates):

| Crate | Purpose | Portability |
|---|---|---|
| `owly-awdl` | AWDL protocol: frames, TLVs, synchronization, election, channel sequence, data plane | ✅ **Fully portable** (sans-IO, `no_std`, pure Rust, zero Linux dependencies) |
| `owly-airdrop` | AirDrop protocol (TLS, certificates, file transfer) | ✅ Mostly portable (`tokio` + `rustls`; `nix` sandbox dependency needs replacement) |
| `owly-radio` | Wireless radio backend | ❌ **Must be rewritten** |
| `owlyd` | Daemon | ⚠️ D-Bus must be replaced with XPC |
| `owly-cli` / `omdrop-owl` | CLI / status bar plugin | ✅ Peripheral |

### Linux Capabilities Required by `owly-radio`

```
1. nl80211 + netlink   → Create monitor virtual interface, inject raw 802.11 frames, switch channels
2. TAP device (awdl0)  → Provide link-layer interface to the IP stack
3. nmcli / ip / ping   → Manage Wi-Fi connections
4. CAP_NET_ADMIN/RAW   → Permission model
```

macOS lacks all four: **there is no mac80211 framework**, and third-party kexts do not provide monitor mode or raw frame injection.

## 4. Existing Building Blocks on macOS

[`Network-Weather/mt76-usb-macos`](https://github.com/Network-Weather/mt76-usb-macos) (2026-09, research-grade):

- Pure userspace via libusb / IOKit; **no kext, no root required, does not affect SIP**
- Supports **MT7921U / MT7925U** USB Wi-Fi adapters
- **Receive path works**: 2.4 / 5 / 6 GHz, 160 MHz, outputs radiotap pcap
- **Injection is experimental**: the C version implements MT7921 TXWI injection ("60 spaced probe frames succeeded"), not release-verified

In short: **frame reception is verified, and frame injection has a prototype.**

## 5. Two Porting Paths

### Path A: USB Wi-Fi Adapter + Userspace Radio Backend (No Kext Required)

```
Hardware:  ALFA AWUS036AXML (MT7921U) or Netgear A9000 (MT7925U)   ~¥300–600
   ↓
Low-level: mt76-usb-macos (monitor RX + frame injection)
   ↓
Adapter:   Implement owly-radio's Backend trait (up / down / recover)
            + channel control (6 / 44 / 149) + 64 ms slot timing
   ↓
Reuse:     owly-awdl + owly-airdrop (compile as-is for macOS)
   ↓
Data plane: macOS lacks TAP → utun + userspace ARP/ND, or built-in smoltcp in Rust
```

| Item | Assessment |
|---|---|
| Protocol layer effort | 2–4 weeks (practically free) |
| Radio backend effort | **2–3 months** (slot timing is the hard part) |
| Data plane bridging | 3–4 weeks |
| Total | **4–6 months** (solo developer familiar with Rust + 802.11) |
| Major risks | USB injection stability unverified; AWDL slots are extremely timing-sensitive |

### Path B: Wait for `MtkWlan` to Implement Phase C

The author lists AWDL as Phase C of the feasibility study. Once implemented in the driver, the radio backend only needs to call driver interfaces, reducing effort to **a few weeks**. Downside: **no timeline**.

## 6. Unavoidable Limitations

Even if porting succeeds, it will only be a **standalone App / CLI**, **not native system AirDrop** — it cannot hook into `sharingd`, so Finder right-click, the Share menu, and dragging onto Dock icons will not exist. The experience will be "open a window, pick a file, send to iPhone".

## 7. Practical Recommendations

| Option | Cost | Time | Experience |
|---|---|---|---|
| **LocalSend** | Free | 5 minutes | 90% close to AirDrop |
| **Raspberry Pi + USB Wi-Fi running Owly** | ~¥300 | Half a day | True AWDL, relayed via Pi |
| **Port it yourself (Path A)** | ¥300–600 + 4–6 months | Long | Standalone App |
| Wait for driver Phase C | 0 | Unknown | Potentially native |

## 8. If You Want to Build It, Verify This Step First

> **Using the `mt76-usb-macos` injection demo on macOS, transmit 1,000 consecutive frames without crashing**

This is the make-or-break gate for the entire path:

- Injection is stable → everything else is an engineering problem
- Injection is unstable → Path A is dead; only waiting for Phase C remains

## References

- [MtkWlanNative issue #2 — No AWDL interface](https://github.com/watchthelight-labs/mt7925-hackintosh-wifi-native/issues/2)
- [Owly — AirDrop for non-Apple devices](https://github.com/t4t5/owly)
- [OWL — Open Wireless Link](https://github.com/seemoo-lab/owl)
- [One Billion Apples' Secret Sauce (Paper)](https://arxiv.org/abs/1803.09088)
- [mt76-usb-macos — macOS userspace monitor driver](https://github.com/Network-Weather/mt76-usb-macos)
- [itlwm issue #292 — AWDL not supported (Intel cards face the same limitation)](https://github.com/OpenIntelWireless/itlwm/issues/292)

---

<a id="简体中文"></a>

# AirDrop / AWDL 在第三方网卡上的可行性分析

> 结论先行：**协议层可以直接复用，卡点在 macOS 的 raw 802.11 注入能力。移植可行，但要 4–6 个月工作量；短期建议用 LocalSend 或树莓派桥接。**

## 一、问题：缺 `awdl0` 接口

本机（MT7925 + `MtkWlanNative` 0.4.11）没有 `awdl0`：

```bash
$ ifconfig awdl0
ifconfig: interface awdl0 does not exist
```

驱动作者在 [issue #2](https://github.com/watchthelight-labs/mt7925-hackintosh-wifi-native/issues/2) 里说明：

> `ifconfig awdl0` finds no interface. … The feasibility spike for AWDL on the MT7925 is **phase C of the Wi-Fi plan**.

受影响的功能：

| 功能 | 依赖 AWDL |
|---|---|
| AirDrop | ✅ |
| AirPlay 直连 | ✅ |
| Sidecar（iPad 副屏） | ✅ |
| 连续互通相机 | ✅ |
| 通用控制 | ✅ |
| Handoff（接力） | ✅ |
| Apple Watch 解锁 | ✅ |
| iPhone 镜像 | ✅ |

## 二、AWDL 是什么

苹果私有的点对点 Wi-Fi 协议（Apple Wireless Direct Link）：

- 复用同一块网卡，在 **64 ms 时隙**内于「当前 AP 信道」和「社交信道（6 / 44 / 149）」之间来回切换
- 用 802.11 管理帧（Action frames）广播、同步时钟、选主节点
- 用户无感知，正常上网不受影响

苹果的 Broadcom 驱动内建这套逻辑；第三方驱动（`MtkWlan`、`itlwm`）只实现了「连 AP + 跑数据」。

协议已被逆向：[One Billion Apples' Secret Sauce: Apple Wireless Direct Link](https://arxiv.org/abs/1803.09088)，并开源了 Linux 实现 [OWL](https://github.com/seemoo-lab/owl)。

## 三、可参考的实现：Owly

[`t4t5/owly`](https://github.com/t4t5/owly)（原 `omdrop-owl`，Rust，2.9k 星）—— Linux 上给非 Apple 网卡做 AirDrop，**头号支持卡就是 MT7925**。

架构（6 个 crate）：

| crate | 作用 | 可移植性 |
|---|---|---|
| `owly-awdl` | AWDL 协议：帧、TLV、同步、选举、信道序列、数据面 | ✅ **完全可移植**（sans-IO、no-std、纯 Rust，零 Linux 依赖） |
| `owly-airdrop` | AirDrop 协议（TLS、证书、文件传输） | ✅ 基本可移植（tokio + rustls，`nix` 沙箱依赖需替换） |
| `owly-radio` | 无线后端 | ❌ **必须重写** |
| `owlyd` | 守护进程 | ⚠️ D-Bus 需换成 XPC |
| `owly-cli` / `omdrop-owl` | CLI / 状态栏插件 | ✅ 外围 |

### `owly-radio` 依赖的 Linux 能力

```
1. nl80211 + netlink   → 创建 monitor 虚拟接口、注入原始 802.11 帧、切信道
2. TAP 设备 (awdl0)     → 给 IP 层提供链路层接口
3. nmcli / ip / ping    → 管理 Wi-Fi 连接
4. CAP_NET_ADMIN/RAW    → 权限模型
```

macOS 这四样都没有：**没有 mac80211 框架**，第三方 kext 不提供 monitor 模式或帧注入。

## 四、macOS 上已有的积木

[`Network-Weather/mt76-usb-macos`](https://github.com/Network-Weather/mt76-usb-macos)（2026-09，研究级）：

- 纯用户态，走 libusb / IOKit，**不需要 kext、不需要 root、不影响 SIP**
- 支持 **MT7921U / MT7925U** USB 网卡
- **接收路径已工作**：2.4 / 5 / 6 GHz，160 MHz，输出 radiotap pcap
- **注入是实验性的**：C 版实现了 MT7921 的 TXWI 注入，「60 个间隔试探帧成功过」，未做发布验证

即：**帧接收已验证，帧注入有原型。**

## 五、两条移植路线

### 路线 A：USB 网卡 + 用户态 radio backend（不需要 kext）

```
硬件:  ALFA AWUS036AXML (MT7921U) 或 Netgear A9000 (MT7925U)   ~¥300–600
   ↓
底层:  mt76-usb-macos（monitor 收 + 注入）
   ↓
适配:  实现 owly-radio 的 Backend trait（up / down / recover）
        + 信道控制（6 / 44 / 149）+ 64 ms 时隙时序
   ↓
复用:  owly-awdl + owly-airdrop（原样编译到 macOS）
   ↓
数据面: macOS 无 TAP → utun + 用户态 ARP/ND，或在 Rust 内建 smoltcp
```

| 项 | 评估 |
|---|---|
| 协议层工作量 | 2–4 周（几乎白拿） |
| radio backend 工作量 | **2–3 个月**（时隙时序是难点） |
| 数据面桥接 | 3–4 周 |
| 总计 | **4–6 个月**（单人，熟悉 Rust + 802.11） |
| 主要风险 | USB 注入稳定性未验证；AWDL 时隙对时序极敏感 |

### 路线 B：等 `MtkWlan` 实现 phase C

作者把 AWDL 列为可行性研究的 phase C。等驱动内实现后，radio backend 只需调用驱动接口，工作量降到**几周**。缺点：**没有时间表**。

## 六、绕不过的限制

即使移植成功，也只是**独立 App / CLI**，**不会变成系统原生 AirDrop** —— 接不进 `sharingd`，Finder 右键、分享菜单、拖到 Dock 图标都不会有。体验是「打开窗口选文件发给 iPhone」。

## 七、务实建议

| 方案 | 成本 | 时间 | 体验 |
|---|---|---|---|
| **LocalSend** | 免费 | 5 分钟 | 90% 接近 AirDrop |
| **树莓派 + USB 网卡跑 Owly** | ~¥300 | 半天 | 真 AWDL，经 Pi 转发 |
| **自己移植（路线 A）** | ¥300–600 + 4–6 个月 | 长 | 独立 App |
| 等驱动 phase C | 0 | 未知 | 可能成为原生 |

## 八、如果要动手，先验证这一步

> **在 macOS 上用 mt76-usb-macos 的注入 demo，连续发 1000 个帧不崩**

这是整条路线的生死线：

- 注入稳定 → 剩下都是工程问题
- 注入不稳定 → 路线 A 作废，只能等 phase C

## 参考

- [MtkWlanNative issue #2 — No AWDL interface](https://github.com/watchthelight-labs/mt7925-hackintosh-wifi-native/issues/2)
- [Owly — AirDrop for non-Apple devices](https://github.com/t4t5/owly)
- [OWL — Open Wireless Link](https://github.com/seemoo-lab/owl)
- [One Billion Apples' Secret Sauce (论文)](https://arxiv.org/abs/1803.09088)
- [mt76-usb-macos — macOS 用户态 monitor 驱动](https://github.com/Network-Weather/mt76-usb-macos)
- [itlwm issue #292 — AWDL 不支持（Intel 卡同样受限）](https://github.com/OpenIntelWireless/itlwm/issues/292)
