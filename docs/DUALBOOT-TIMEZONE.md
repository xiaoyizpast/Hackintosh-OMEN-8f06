[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Windows + macOS Dual-Boot 8-Hour Clock Drift Fix

## 1. Symptom & Root Cause

- **Symptom**: After rebooting from macOS into Windows, Windows time is behind by exactly **8 hours** (for UTC+8, e.g., `14:20` shows as `06:18`).
- **Root Cause**: The motherboard RTC stores no timezone metadata. **macOS / Linux** store **UTC**, whereas **Windows** defaults to **Local Time**.

## 2. Recommended Fix: Switch Windows RTC to UTC (`RealTimeIsUniversal = 1`)

### Option A: One-Click in Our Windows GUI Wizard (Easiest)
Open **`installer\windows\安装与制作EFI（双击运行）.bat`**, switch to the **「双系统与 U 盘避坑工具箱」** tab, and click **「一键修复双系统 8 小时时间差」**.

### Option B: Standalone PowerShell Script (Run as Administrator)
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\windows\fix-windows-utc-time.ps1"
```
This sets `HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation\RealTimeIsUniversal = 1` (DWORD), switches NTP peers from `time.windows.com` (often unreachable in China) to `ntp.aliyun.com,0x8 ntp.tencent.com,0x8`, enables `w32time`, and forces a resync.

## 3. Verification & Rollback

```powershell
# Verify (expected: 1)
Get-ItemPropertyValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' -Name 'RealTimeIsUniversal'
w32tm /query /status

# Rollback to Windows default Local Time RTC:
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\windows\revert-windows-local-time.ps1"
```

> **Tip**: Disabling Windows **Fast Startup** is also recommended when dual-booting frequently to prevent hibernated partition or clock anomalies.

---

<a id="简体中文"></a>

# Windows + macOS 双系统时间异常（差 8 小时）修复手册

## 1. 现象与根因

- **现象**：从 macOS 重启进入 Windows 后，Windows 系统时间固定慢 **8 小时**（例如实际 `14:20` 显示为 `06:18`），手动调准后切回 macOS 再切回 Windows 又会偏差 8 小时。
- **根因**：主板硬件时钟（RTC）本身不带时区信息——**macOS / Linux** 默认按 **UTC** 读写主板 RTC，而 **Windows** 默认按 **本地时间（Local Time）** 读写主板 RTC。

## 2. 推荐修复方案：让 Windows 改用 UTC 读写 RTC

### 方式 A：在 Windows 图形向导中一键点击（最省心）
双击 **`installer\windows\安装与制作EFI（双击运行）.bat`**，切到 **「双系统与 U 盘避坑工具箱」** 标签页，直接点 **「一键修复双系统 8 小时时间差」**（支持一键回滚）。

### 方式 B：终端（管理员）运行独立脚本
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\windows\fix-windows-utc-time.ps1"
```
脚本会自动完成：
1. 写入 `HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation\RealTimeIsUniversal`（`REG_DWORD = 1`）；
2. 将 Windows NTP 时间源从国内常超时的 `time.windows.com` 切换为 `ntp.aliyun.com,0x8 ntp.tencent.com,0x8`；
3. 启动并重启 `w32time` 服务，强制同步一次网络时间。

## 3. 常见报错与额外检查

- **`此计算机没有重新同步，因为没有可用的时间数据`**：因默认 `time.windows.com` 超时所致，切换阿里云/腾讯云 NTP 即可恢复自动对时；即使对时前报错，只要 `RealTimeIsUniversal = 1` 写入成功，时间会立刻按 UTC 跳回正确值。
- **时区与快速启动**：确认 Windows 时区为 `China Standard Time`（不开启夏令时），建议关闭「快速启动」避免双系统共享分区或时钟异常。

## 4. 验证与回滚

```powershell
# 验证（预期输出：1）
Get-ItemPropertyValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' -Name 'RealTimeIsUniversal'
w32tm /query /status

# 回滚为 Windows 默认本地时间模式：
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\windows\revert-windows-local-time.ps1"
```
