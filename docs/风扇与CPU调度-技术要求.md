[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Fan Control & CPU Scheduling / Power Management: Technical Requirements

> Target machine: HP OMEN 16-ap1xxx (board `8F06`), Ryzen 9 9955HX (Zen 5 Fire Range, 16C/32T), macOS 26.7.3 (25G342), OpenCore 1.0.8.
> Written: 2026-12-09. Evidence levels follow `AGENTS.md`: `[Verified]` measured/observed, `[Hypothesis]` reasoned without measurement, `[Speculation]` intuition only.

---

## 0. Define Boundaries First

| Goal | Current Status | Position of This Document |
|---|---|---|
| Read fan RPM, CPU/GPU temperature, EC power state | Partially feasible (SMC has temps, no fans) | **Required**, and must come first |
| Make macOS see the fans (`iStat` / `Macs Fan Control` display them) | Not working; SMC lacks `F0Ac` and related keys | **Required**, minimum bar for "usable" |
| Manually set fan speed | Not working; EC manual bit unknown | **Conditionally required**: only if the manual bit can be read |
| Cap CPU power (STAPM/PPT) to lower noise and temperature | Not working; missing `NMSMN` kext + `RyzenAdj` | **Required**, lowest risk and most direct payoff |
| Modify macOS thread scheduling (pin cores, scheduling policies) | Unrealistic | **Out of scope**, see §2.4 |
| Custom temperature-driven fan curves | Depends on the items above | **Do last**, implemented in userspace |

In one sentence: **make it visible first, then make it controllable; for scheduling, only enforce power limits and do not touch kernel thread scheduling.**

---

## 1. Fan Control

### 1.1 Factual Baseline (Why It Is Hard)

- `[Verified]` macOS SMC has **zero fan keys**: `FNum`/`F0Ac`/`F0Mn`/`F0Mx`/`F0Tg` are all absent; `SMCAMDProcessor` only supplies temperature and voltage. As a result, no fan utility in macOS can see the fans.
- `[Verified]` ACPI `FAN0` is a stub: `_FSL` only writes `FSLV` and never touches the EC; BIOS fan control lives entirely inside EC firmware, so the OS can only intervene via EC registers.
- `[Verified]` Linux projects for the same chassis (`nbfc-linux`, OmenMon, `omen-fan`) control fans by writing to the EC, proving **the registers exist and are writable**:
  - Common write entry points: `0x2C` (XSS1, fan duty/level), `0x2D` (some models);
  - Common readback: `0x2E` (RPM or percentage), `0xB0–0xB7` (multi-fan RPM table);
  - Manual-mode flags: near `0x62` (OMCC), `0x63` (XFCD) — **exact bit definitions are undocumented and must be measured**.
- `[Verified]` A read-only channel is already in place: `SSDT-ECRB` (`ECRB(offset)` dynamic OperationRegion reading one byte) + `ECProbe.kext` v0.3.0 (inert by default, gated by boot-arg `ecprobe=1`, 45 s delay before first read, 8 bytes per callback, stop on first error).
- `[Verified]` Hard lesson from earlier: v0.2 read 384 bytes in one burst 8 s after boot → **hung on the Apple logo**, proving that reading the EC too fast alone can kill boot. Writing carries even higher risk.

### 1.2 Staged Delivery (Each Stage Independently Usable & Reversible)

#### F0: Read-Only Telemetry (Ready, Needs Verification)
- **Input**: `ECRB` method.
- **Output**: IORegistry publishes three windows `EC000_0FF`, `EC3D0_3FF`, `EC500_54F` + `FanState` (set/get percentage, `man=`, dual-fan RPM).
- **Acceptance**: `sudo bash tools/ecprobe/install.sh install` → reboot → `enable` → reboot → 45 s after login `status` shows `ECProbeState=done`, all three windows non-zero, `fan1`/`fan2` RPM within < 10% of BIOS/Windows readings.
- **Failure modes**: Apple logo hang (EC crashed by reads), `ECProbeState=no-ECRB-method` (SSDT not injected), all-zero windows (wrong offsets).
- **Cost**: 1 reboot per verification; power-button hard reset if hung.

#### F1: Expose Fans to macOS (SMC Layer, No EC Writes)
- **Requirement**: write a VirtualSMC plugin (or standalone kext) registering `FNum=2`, `F0Ac`/`F1Ac` (actual RPM), `F0Mn`/`F0Mx` (min/max), `F0Tg` (target), `F0ID`.
- **Data source**: RPM read by F0; start with conservative min/max constants (e.g. 2000/6000) and refine from EC readings later.
- **Acceptance**: `iStat Menus` / `Macs Fan Control` list two fans and display RPM responding to load; **no EC writes in this stage, near-zero risk**.
- **Dependency**: F0 must first provide trustworthy RPM data.
- **Effort**: `[Hypothesis]` 1–2 days (SMC keyinfo formatting is the main pitfall; `SMCProcessor` in VirtualSMC source can be used as reference).

#### F2: Manual Fan Speed Control (EC Writes)
- **Hard prerequisite**: F0 must **read** the manual-mode bit and confirm its semantics — i.e. after setting a bit, the fan stops following the EC curve. **If it cannot be read, stop here and do not attempt F2.**
- **Interface**: add an `ECWR(offset, value)` SSDT method (`Store` into dynamic Region), kernel-only; userspace dispatches via kext `IOUserClient` (`setFanPercent`).
- **Safety interlocks (all mandatory)**:
  1. Clamp written value to `[firmware_min, 100%]`; reject any out-of-range input immediately;
  2. Read old value before writing, read back 200 ms after writing to verify, and roll back on mismatch;
  3. 3 consecutive write failures → stop and restore auto mode;
  4. Re-arm on `stop()` / unload / sleep-wake to prevent the EC from getting stuck half-manual after a reset;
  5. Rate-limit all writes (≥ 1 s interval); never write in interrupt context.
- **Acceptance**: set 30% → RPM drops noticeably and stabilizes within 3 s; set 100% → RPM rises; `rollback` returns fans to auto curve; 24 h continuous operation without anomalies; still controllable after sleep/wake (or explicitly document "re-arm required after wake").
- **Failure modes**: fan stalls (**dangerous** — immediately hold power button and clear NVRAM / roll back), EC lockup breaking keyboard/power button, boot hang.
- **Cost**: `[Speculation]` 3–5 days, at least 5–8 reboots; real risk of encountering a "fan stopped" event once.

#### F3: Curve Control (Userspace)
- Daemon maps temperature → duty cycle and sends commands to F2; state files live in `/Users/Shared/fan.*` (following the brightness daemon convention).
- **Acceptance**: fan ramps up within 30 s of load increase; slows down within 60 s of cooldown; exiting the daemon immediately restores auto mode.

---

## 2. CPU Scheduling & Power Management

### 2.1 Current Reality (Why "Scheduling" Cannot Be Done Literally)
- `[Verified]` macOS's scheduler and XCPM are closed-source and only recognize Intel's `X86PlatformPlugin`; on AMD, `machdep.xcpm.mode=0`, so the OS falls back to a generic "just run" path.
- `[Verified]` This machine currently relies on `AMDRyzenCPUPowerManagement` (`wtf.spinach.*`) + `SMCAMDProcessor` for P-States and temperature; observed 4225 MHz all-core and up to 5.4 GHz single-core bins (`[Hypothesis]`, not exhaustively verified).
- Conclusion: **there is no legitimate kernel API to "change scheduling policy"**. `thread_policy_set` only sets affinity/QoS hints from userspace for a process's own threads; forcing scheduler changes from a kext is out-of-bounds and macOS does not guarantee compliance.

Therefore, "CPU scheduling requirements" translate into three concrete layers: **visibility (telemetry) → containment (power limits) → hints (userspace QoS/affinity)**.

### 2.2 C1: Telemetry (Low Risk, Do First)
| Metric | Source | Notes |
|---|---|---|
| Per-core frequency | MSR `0xC0010293` (`CUR_FREQ`) or APERF/MPERF (`0xC00000E7`/`0xE8`) | Readable via existing `AMDRyzenCPUPowerManagement`; first confirm the IORegistry key names it publishes |
| Package power | SMU PM Table (requires SMN access) or RAPL MSR `0xC001029B` | RAPL is not guaranteed on AMD; verify empirically |
| Temperature | Existing: `TC0P/TC0D/TC0E/TC0F`, `SMCAMDProcessor` | `[Verified]` Idle 82–83 °C, full load 75.6 °C (suspicious readings — needs cross-checking) |
| Current / Power limits | SMU mailbox reading STAPM/PPT/TDC/EDC | Shares channel with C2 |

- **Acceptance**: a script under `tools/cpu/` (≤ 40 lines) prints "per-core frequency + package temperature + whether power-throttled", matching the order of magnitude of `powermetrics` (Intel-only) or Windows HWiNFO.

### 2.3 C2: Power Limits (Highest Payoff, Medium Risk)
- **Essence**: equivalent to the "Ryzen Laptop Power Profile" in 1401 — i.e., `RyzenAdj` `--stapm/--slow/--fast/--tctl-temp`.
- **Prerequisites (all currently missing)**:
  | Dependency | Status | How to Obtain |
  |---|---|---|
  | `NMSMN.kext` (SMN/PCI indirect access + caller entitlement) | Not installed | `nullmoth-setup.sh --ryzen-power on` from the full NullMoth driver package |
  | `nmsmn=1` boot-arg | Not set | Automatically written to config + NVRAM by the same script |
  | `RyzenAdj` build (hash `a97c6b71…`) | Not installed | Same as above (script only accepts whitelisted hash) |
- **Support**: `[Verified]` `RyzenAdj` v0.19.0 changelog explicitly lists "Add basic Dragon Range and Fire Range support" (PR #359); 9955HX is Fire Range and **within support scope**, though "basic" means not all SMU fields exist — verify with `--info`.
- **Technical requirements**:
  1. Install strictly via `nullmoth-setup.sh` (backs up config, rebuilds & validates aux KC, rolls back automatically on failure) — **do not hand-inject the kext**;
  2. Limits must satisfy `sustained ≤ slow ≤ fast`, temperature 50–100;
  3. The default profile (13/14/15 W @ 70 °C) is too conservative for 9955HX; use `25:30:35:90` for initial testing;
  4. The daemon writes every 30 s as a continuous override; disabling must explicitly run `off` (clearing job + kext + boot-arg), not just removing the daemon.
- **Acceptance**: `--info` reports SMU version and current limits; after setting limits, `Cinebench R23` multi-core drops measurably (expected −40% to −60%), full-load temp and fan noise drop; running `off` and rebooting restores stock behavior.
- **Failure modes**: `--info` reports "not supported" (SMU table mismatch, harmless); aux KC rebuild fails (script rolls back, 1 reboot needed); illegal write hangs the machine (`[Speculation]` low probability, SMU normally returns an error).
- **Cost**: `[Hypothesis]` half a day, 2–3 reboots + 1 benchmark run.

### 2.4 C3: Scheduling Hints (Userspace, Advisory Only)
- Allowed: `QOS_CLASS_USER_INTERACTIVE` to boost interactive thread priority, hinting DSH/IDE affinity (`thread_policy_set` + `THREAD_AFFINITY_POLICY`), `taskpolicy -c` tuning.
- **Not allowed**: modifying the scheduler from a kext, hijacking `sched_*`, or spoofing P-State tables to trick XCPM — historically such hacks yield "boots, but stutters randomly".
- **Acceptance**: **no hard metric**; simply record whether app stutter correlates with low-frequency/efficiency execution as an application-level finding from C1 data.

---

## 3. Delivery Order & Decision Gates

```
F0 Read-Only Probe ──► F1 SMC Fan Keys ──► [Gate A: Manual bit found?] ──► F2 Write EC ──► F3 Curve
C1 Telemetry ────────► C2 Power Limits (independent, parallelizable)
```

- **Gate A (hard gate)**: inside F0's `EC000_0FF` / `EC500_54F` windows, locate the bit that stops RPM from following the EC curve after writing `0x2C`. **If Gate A fails, F2/F3 are permanently shelved** (consistent with `STATE.md`'s "Permanently Out of Scope: Fan Speed Control").
- **Priority**: C2 > F1 > F0 verification > C1 > (after Gate A) F2/F3. Rationale: C2 delivers the most direct payoff (lower heat and noise), carries the lowest risk, and does not touch the EC.

## 4. General Engineering Requirements (Both Tracks)

1. **One change = one script = one sudo = one reboot**; every script must support `install|status|rollback`.
2. Back up before any write, verify via readback after write, auto-rollback on failure.
3. Diagnostic output ≤ 40 lines; never require the user to paste a full `ioreg`.
4. Tag conclusions with evidence levels; every proposal must state failure modes and cost.
5. Clean up temporary kexts/config entries and `*.bak-*` files on ESP after experiments conclude.
6. Non-invasive EC reads must be "slow and small": ≤ 8 bytes per burst, ≥ 5 ms interval, stop on first error (lesson from v0.2 boot hang).

## 5. Immediate Next Steps (by Priority)

1. **C2 feasibility pre-check**: verify whether `--info` recognizes the Fire Range SMU on 25G342 (requires driver package first).
2. **F0 verification**: `tools/ecprobe/install.sh install` → `enable`, dump all three windows.
3. **F1 design**: once F0 provides RPM data, write a VirtualSMC plugin to make fans visible to macOS first.

---

<a id="简体中文"></a>

# 风扇控制与 CPU 调度/功耗管理：技术要求

> 适用机器：HP OMEN 16-ap1xxx（board `8F06`），Ryzen 9 9955HX（Zen5 Fire Range，16C/32T），macOS 26.7.3 (25G342)，OpenCore 1.0.8。
> 编写时间：2026-12-09。证据等级按 `AGENTS.md` 标注：`[已验证]` 有实测、`[假设]` 有推理无实测、`[猜测]` 仅直觉。

---

## 0. 先划清边界

| 目标 | 现在的状态 | 本文件的态度 |
|---|---|---|
| 读到风扇转速、CPU/GPU 温度、EC 里的功耗状态 | 部分可行（SMC 有温度，没有风扇） | **要**，且必须先做 |
| 让 macOS 看见风扇（`istat`/`Macs Fan Control` 能显示） | 不行，SMC 里没有 `F0Ac` 等键 | **要**，这是"能用"的最低标准 |
| 手动设定风扇转速 | 不行，不知道 EC 手动位 | **有条件地要**：读到手动位才做 |
| 限制 CPU 功耗（STAPM/PPT）、降噪降温 | 不行，缺 NMSMN kext + RyzenAdj | **要**，风险最低、收益最直接 |
| 改 macOS 线程调度（指定核心、调度策略） | 不现实 | **不做**，说明见 §2.4 |
| 风扇曲线按温度自定义 | 依赖上面两项 | **最后做**，做在用户态 |

一句话：**先做"看得见"，再做"改得动"，调度那部分只做功耗墙，不碰线程调度。**

---

## 1. 风扇控制

### 1.1 事实基础（为什么难）

- `[已验证]` macOS 侧 SMC 键里**一个风扇键都没有**：`FNum`/`F0Ac`/`F0Mn`/`F0Mx`/`F0Tg` 全部缺失，`SMCAMDProcessor` 只提供温度与电压。所以系统里任何风扇软件都看不到风扇。
- `[已验证]` ACPI 里的 `FAN0` 是个空壳：`_FSL` 只写 `FSLV`，不碰 EC；BIOS 的风扇控制完全在 EC 固件里，操作系统只能通过 EC 寄存器干预。
- `[已验证]` 同型号的 Linux 项目（`nbfc-linux`、OmenMon、`omen-fan`）确实靠写 EC 实现风扇控制，说明**寄存器存在且可写**：
  - 常见写入口：`0x2C`（XSS1，风扇占空比/档位）、`0x2D`（部分机型）；
  - 常见读回：`0x2E`（RPM 或百分比）、`0xB0–0xB7`（多风扇 RPM 表）；
  - 手动模式标志：`0x62`（OMCC）附近、`0x63`（XFCD）——**具体位没有公开文档，必须实测**。
- `[已验证]` 我们已经具备只读通道：`SSDT-ECRB`（`ECRB(offset)` 动态 OperationRegion 读一个字节）+ `ECProbe.kext` v0.3.0（默认惰性、boot-arg `ecprobe=1` 门控、45 s 后才读、每回调 8 字节、失败即停）。
- `[已验证]` 曾有一次教训：v0.2 在启动 8 秒后一次性读 384 字节 → **卡苹果标**；说明"EC 读太快"本身就能搞死启动。写入的风险只会更高。

### 1.2 分级交付（每级独立可用、独立回滚）

#### F0：只读遥测（已具备，需验证）
- **输入**：`ECRB` 方法。
- **输出**：IORegistry 发布 `EC000_0FF`、`EC3D0_3FF`、`EC500_54F` 三个窗口 + `FanState`（set/get 百分比、`man=`、两路 RPM）。
- **验收**：`sudo bash tools/ecprobe/install.sh install` → 重启 → `enable` → 重启 → 登录 45 s 后 `status` 能看到 `ECProbeState=done`、三个窗口非全零、`fan1`/`fan2` RPM 与 BIOS/Windows 读数相差 < 10%。
- **失败形态**：卡苹果标（EC 被读崩）、`ECProbeState=no-ECRB-method`（SSDT 没注入）、窗口全 0（偏移不对）。
- **代价**：每次验证 1 次重启；卡住需长按电源。

#### F1：让系统看见风扇（SMC 层，不动 EC）
- **需求**：写一个 VirtualSMC 插件（或独立 kext），注册 `FNum=2`、`F0Ac`/`F1Ac`（实际转速）、`F0Mn`/`F0Mx`（上下限）、`F0Tg`（目标）、`F0ID`。
- **数据来源**：F0 读到的 RPM；上下限先用保守常量（如 2000/6000），后续从 EC 读数修正。
- **验收**：`istat menus` / `Macs Fan Control` 能列出两个风扇并显示 RPM，数值随负载变化；**这一步不写 EC，风险接近零**。
- **依赖**：F0 必须先给出可信 RPM。
- **工作量**：`[假设]` 1–2 天（SMC 键的 keyinfo 格式是主要坑，VirtualSMC 源码里有 `SMCProcessor` 可抄）。

#### F2：手动设定转速（写 EC）
- **前置门槛（硬性）**：F0 必须**读到**手动模式位并确认语义——即"写某个位之后，风扇不再跟 EC 曲线走"。**读不到就停在这里，不做 F2。**
- **接口**：新增 `ECWR(offset, value)` SSDT 方法（`Store` 进动态 Region），权限只给内核侧；用户态通过 kext 的 `IOUserClient`（setFanPercent）下发。
- **安全联锁（缺一不可）**：
  1. 写值范围钳制在 `[固件下限, 100%]`，任何越界直接拒绝；
  2. 写入前先读回旧值，写入后 200 ms 读回校验，不一致即回滚；
  3. 连续 3 次写失败 → 停手并恢复自动模式；
  4. `stop()`/卸载/休眠唤醒后重新 arm，防止 EC 复位后停在半手动状态；
  5. 所有写操作有速率限制（≥ 1 s 一次），禁止在中断上下文写。
- **验收**：设 30% → 3 s 内 RPM 明显下降且稳定；设 100% → RPM 上升；`rollback` 后风扇回到自动曲线；连续 24 h 无异常；睡眠唤醒后仍可控（或明确记录"唤醒后需重新 arm"）。
- **失败形态**：风扇停转（**危险**，需立刻长按电源并清 NVRAM/回滚）、EC 锁死导致键盘/电源键异常、卡启动。
- **代价**：`[猜测]` 3–5 天，含至少 5–8 次重启；有一次"风扇不转"的实战风险。

#### F3：曲线控制（用户态）
- 守护进程按温度→占空比映射下发 F2；状态文件放 `/Users/Shared/fan.*`（沿用亮度守护进程的模式）。
- **验收**：负载上升 30 s 内转速跟上；温度回落 60 s 内降速；退出守护进程立即恢复自动。

---

## 2. CPU 调度与功耗管理

### 2.1 现状（为什么"调度"不能按字面做）
- `[已验证]` macOS 的调度器与 XCPM 都是闭源、且只认 Intel 的 `X86PlatformPlugin`；AMD 上 `machdep.xcpm.mode=0`，系统走的是"能跑就行"的通用路径。
- `[已验证]` 本机目前靠 `AMDRyzenCPUPowerManagement`（`wtf.spinach.*`）+ `SMCAMDProcessor` 提供 P-State 与温度；实测全核 4225 MHz、单核可达 5.4 GHz 档位（`[假设]`，未逐一验证）。
- 结论：**内核里没有合法的"改调度策略"接口**。`thread_policy_set` 只能从用户态对自己线程设亲和/QoS，kext 强行改属于越权，且 macOS 不保证遵守。

所以"CPU 调度技术要求"落地成三件事：**看得见（遥测）→ 限得住（功耗墙）→ 建议得了（QoS/亲和性，用户态）**。

### 2.2 C1：遥测（低风险，先做）
| 指标 | 来源 | 说明 |
|---|---|---|
| 每核频率 | MSR `0xC0010293`（CUR_FREQ）或 APERF/MPERF（`0xC00000E7`/`0xE8`） | 已有 `AMDRyzenCPUPowerManagement` 可读，先确认它发布到 IORegistry 的键名 |
| 封装功耗 | SMU PM Table（需要 SMN 访问）或 RAPL MSR `0xC001029B` | RAPL 在 AMD 上不一定可用，需实测 |
| 温度 | 已有：`TC0P/TC0D/TC0E/TC0F`、`SMCAMDProcessor` | `[已验证]` 空闲 82–83 °C、满负载 75.6 °C（读数本身可疑，需交叉验证） |
| 电流/功耗墙 | SMU mailbox 读 STAPM/PPT/TDC/EDC | 与 C2 共用通道 |

- **验收**：`tools/cpu/` 下一个脚本 40 行内打印"每核频率 + 封装温度 + 是否触发功耗墙"，与 `powermetrics`（Intel 才有）或 Windows 下 HWiNFO 的数值量级一致。

### 2.3 C2：功耗墙（收益最大，风险中等）
- **本质**：等价于 1401 里那个 "Ryzen Laptop Power Profile"，即 RyzenAdj 的 `--stapm/--slow/--fast/--tctl-temp`。
- **前置依赖（当前全缺）**：
  | 依赖 | 状态 | 获取方式 |
  |---|---|---|
  | `NMSMN.kext`（SMN/PCI 间接访问 + 调用者 entitlement） | 未安装 | 完整 NullMoth 驱动包内的 `nullmoth-setup.sh --ryzen-power on` |
  | `nmsmn=1` boot-arg | 未设置 | 同上脚本自动写 config + NVRAM |
  | RyzenAdj 构建（哈希 `a97c6b71…`） | 未安装 | 同上（脚本只接受白名单哈希） |
- **支持性**：`[已验证]` RyzenAdj v0.19.0 的 changelog 明确写了 "Add basic Dragon Range and Fire Range support"（PR #359），9955HX 属于 Fire Range，**在支持范围内**；但 "basic" 意味着不是所有 SMU 字段都有，需要 `--info` 实测。
- **技术要求**：
  1. 只通过 `nullmoth-setup.sh` 安装（它会备份 config、重建 aux KC 并校验、失败自动回滚），**不手写 kext 注入**；
  2. 限值必须满足 `sustained ≤ slow ≤ fast`，温度 50–100；
  3. 默认 profile（13/14/15 W @70 °C）对 9955HX 过于保守，首测用 `25:30:35:90`；
  4. 守护进程 30 s 一次的写入属于"持续覆盖"，关闭时必须显式 `off`（清 job + kext + boot-arg），不能只删守护进程。
- **验收**：`--info` 能读出 SMU 版本与当前限值；设定后 `Cinebench R23` 多核下降可测（预期 −40%~−60%）、满载温度下降、风扇噪音下降；`off` 后重启恢复原状。
- **失败形态**：`--info` 报 "not supported"（SMU 表不匹配，无害）；aux KC 重建失败（脚本回滚，需重启一次）；写入非法值导致死机（`[猜测]` 概率低，SMU 一般返回错误）。
- **代价**：`[假设]` 半天，2–3 次重启 + 1 次性能测试。

### 2.4 C3：调度建议（用户态，只做"建议"）
- 允许做：`QOS_CLASS_USER_INTERACTIVE` 提升交互线程优先级、绑定 DSH/IDE 到大核（`thread_policy_set` + `THREAD_AFFINITY_POLICY`）、`taskpolicy -c` 调优。
- **不做**：kext 里改调度器、劫持 `sched_*`、伪造 P-State 表去骗 XCPM——历史上这类做法只会得到"能开机但随机卡顿"的结果。
- **验收**：**不设硬指标**，只记录"某应用卡顿是否因跑在小核/低频"，作为 C1 数据的应用层结论。

---

## 3. 交付顺序与判定门

```
F0 只读探针 ──► F1 SMC 风扇键 ──► [门 A: 读到手动位?] ──► F2 写 EC ──► F3 曲线
C1 遥测 ─────► C2 功耗墙（独立，可并行）
```

- **门 A（硬门槛）**：F0 的 `EC000_0FF` / `EC500_54F` 窗口里，能定位到"写 0x2C 后转速不再跟曲线"的位。**过不了门 A，F2/F3 永久搁置**（与 `STATE.md` 的「永久不做：风扇转速控制」一致）。
- **优先级**：C2 > F1 > F0 验证 > C1 > （门 A 之后）F2/F3。理由：C2 收益（降温降噪）最直接、风险最低、不碰 EC。

## 4. 通用工程要求（两个方向都适用）

1. **一次改动 = 一个脚本 = 一次 sudo = 一次重启**；脚本必须 `install|status|rollback`。
2. 任何写操作前备份，写后回读校验，失败自动回滚。
3. 诊断输出 ≤ 40 行，不要求用户贴全量 `ioreg`。
4. 结论标证据等级；给方案必须写清失败形态与代价。
5. 实验结束清 ESP 上的临时 kext/config 条目与 `*.bak-*`。
6. 不碰 EC 的读取必须"慢而少"：单次 ≤ 8 字节、间隔 ≥ 5 ms、失败即停（v0.2 卡启动的教训）。

## 5. 现在的下一步（按优先级）

1. **C2 可行性预检**：`--info` 能不能识别 25G342 上的 Fire Range SMU（需要先有驱动包）。
2. **F0 验证**：`tools/ecprobe/install.sh install` → `enable`，把三个窗口 dump 出来。
3. **F1 设计**：拿 F0 的 RPM 数据后写 VirtualSMC 插件，先做到"系统看得见"。
