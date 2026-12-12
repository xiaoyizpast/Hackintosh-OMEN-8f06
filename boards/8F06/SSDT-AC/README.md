[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# SSDT-AC — Fix AC Adapter Status on HP OMEN 16 (Board 8F06)

## Purpose

In the stock HP 8F06 DSDT, `_PSR` reads bit `R400` inside the `H2RA` MMIO window (`0xFE700000 + 0x340`), which always returns `0` under macOS. As a result, macOS perpetually reports **`Battery Power`** even while plugged in.

`SSDT-AC` redirects `_PSR` to read **standard EC RAM offset `0x40` bit0** and notifies `ACAD` whenever AC is plugged/unplugged:

| State | EC `0x40` Value | `bit0` |
|---|---|---|
| AC Plugged In | `0x0B` | `1` |
| On Battery | `0x02` | `0` |

> **Board `8F06` Only** (`103c:8f06`). EC register offsets vary by board — do **not** apply to other laptops.

## Installation (Already Included in Repo `config.plist`)

1. Place `SSDT-AC.aml` in `EFI/OC/ACPI/` and enable it under `ACPI → Add`.
2. Add two `ACPI → Patch` renames targeting `DSDT` (`Count = 1`):
   - `_PSR` (`5F 50 53 52`) → `XPSR` (`58 50 53 52`)
   - `_Q20` (`5F 51 32 30`) → `XQ20` (`58 51 32 30`)
3. Reboot and verify:
   ```bash
   pmset -g batt                                        # 'AC Power' vs 'Battery Power'
   system_profiler SPPowerDataType | grep -A3 "AC Charger"
   ```

## Rebuilding from Source

```bash
iasl -p SSDT-AC.aml SSDT-AC.dsl
```

**License**: MIT (`@xiaoyizpast`).

---

<a id="简体中文"></a>

# SSDT-AC — 修正 HP HyperX OMEN PRO 16（主板 8F06）的交流电状态

## 用途

这台机器的 DSDT 里，电源状态方法 `_PSR` 读的是 `H2RA` 内存窗口（`0xFE700000 + 0x340`）里的 `R400` 位。macOS 读这个窗口拿不到真实值（实测恒为 0），于是**插着充电器也一直显示 `Battery Power`**，电量百分比正常但"是否接电"永远错。

本 SSDT 改为读取**标准 EC RAM 的 `0x40` 字节 bit0**：

| 状态 | EC `0x40` 的值 | bit0 |
|---|---|---|
| 插电 | `0x0B` | 1 |
| 拔电 | `0x02` | 0 |

并在电源插拔时通知 `ACAD`，让状态实时更新。

## 适用机型

**仅 HP 8F06 主板**（HP HyperX OMEN PRO 16 / OMEN 16，子系统 ID `103c:8f06`）。EC 偏移和字段布局因机型/BIOS 批次而异，**其他机型不要直接使用**。

## 安装（本仓库 `config.plist` 已默认集成）

把 `SSDT-AC.aml` 放进 `EFI/OC/ACPI/`，并在 `config.plist` 中配置：

1. **`ACPI → Add`**：启用 `SSDT-AC.aml`
2. **`ACPI → Patch`（两条，Target `DSDT`，`Count=1`）**：

| Comment | Find | Replace | TableSignature |
|---|---|---|---|
| `_PSR to XPSR rename` | `5F 50 53 52`（`_PSR`） | `58 50 53 52`（`XPSR`） | `DSDT` |
| `_Q20 to XQ20 rename` | `5F 51 32 30`（`_Q20`） | `58 51 32 30`（`XQ20`） | `DSDT` |

## 验证与编译

```bash
pmset -g batt
system_profiler SPPowerDataType | grep -A3 "AC Charger"

# 从源码重新编译：
iasl -p SSDT-AC.aml SSDT-AC.dsl
```

## 风险与回滚

- EC 偏移写错仅会导致电池/交流电状态异常，**不会损坏硬件**
- 回滚：在 `config.plist` 中将 `SSDT-AC.aml` 与两条 Patch 设为 `false` 重启即可

**许可**：MIT（`@xiaoyizpast`）。
