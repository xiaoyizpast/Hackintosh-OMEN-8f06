[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# macOS 26.7.3 (Tahoe) Installation, First Boot & ESP Deployment Pitfalls (9 Verified Cases)

> Field record of every real pitfall, root-cause evidence, and verified solution encountered on **HP OMEN 16 (`8F06`, BIOS `F.04`, Ryzen 9 9955HX + RTX 5060 Laptop + MT7925)** from creating an online recovery USB to bypassing the black-screen Setup Assistant, installing `NullMoth v3.4+`, and migrating to the internal ESP.
>
> All 9 workarounds below are now automated inside our **Windows & macOS GUI Wizards** (`installer/`).

## Pitfall 1: `1401 v3.3.0` Fails Repeatedly with AMD Vanilla SHA-256 Mismatch
- **Cause**: `1401 v3.3.0` sent `Accept-Encoding: gzip, deflate` over raw `urllib.request.urlopen()` without decompressing, hashing the `1,939 B` gzip stream instead of the `21,290 B` plaintext (fixed in `1401 v3.4+`).
- **Fix**: Use `1401 v3.4+` or build the OpenCore `1.0.9` EFI via our GUI wizard (`installer/`).

## Pitfall 2: Windows 11 Fails to Format a Removable USB GPT ESP Directly
- **Symptom**: `diskpart` `create partition efi` + `format fs=fat32 quick` on a removable USB stick (`RMB=1`) fails with `Virtual Disk Service error: The operation is not supported on removable media` (`-2147211942`); combining `Set-Partition -GptType` and `-NewDriveLetter` throws `AmbiguousParameterSet`.
- **Fix**: Format Partition 1 as **Basic Data** (`{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}`) `FAT32`, write `EFI\` + flush via `Write-VolumeCache`, remove drive letter, then switch `-GptType` to UEFI ESP (`{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}`) in a **separate** `Set-Partition` call. Automated in our Windows GUI Toolbox & [`tools/windows/toggle-usb-esp.ps1`](../tools/windows/toggle-usb-esp.ps1).

## Pitfall 3: No Native Wi-Fi Menu Inside macOS Recovery
- **Cause**: Apple's `osrecovery.apple.com` currently serves a `25G83` (`26.6.2`) recovery base, earlier than `WTLWirelessNative 0.15.5`'s build whitelist (`25G241 / 25G332 / 25G342`) — though once online, it still downloads and installs final **`26.7.3 (25G342)`**.
- **Fix**: Copy `installer/recovery-kit/WTLWireless/` onto a **visible `FAT32` Basic Data partition** (Recovery does NOT auto-mount hidden ESPs!), open **Utilities → Terminal** in Recovery, and run:
  ```bash
  bash /Volumes/<DataPartition>/RecoveryKit/WTLWireless/recovery-wifi.sh
  ```
  (Or plug in Ethernet via `RealtekRTL8111 3.0.0`. If `WTLWireless is not loaded` after a warm reboot, perform a full cold power-off for several seconds.)

## Pitfall 4: Selecting macOS After Install Silently Reboots Back to Windows
- **Cause**: Without `-v`, kernel/early boot messages are hidden while HP firmware falls back to Windows on reboot.
- **Fix**: Temporarily add `-v` to `boot-args` (and ensure `boot-args` is in `NVRAM → Delete`), enable `ApplePanic=True`, perform a cold boot, and inspect logs using [`tools/windows/grab-oc-logs.ps1`](../tools/windows/grab-oc-logs.ps1) (built into the Windows GUI Toolbox).

## Pitfall 5: macOS 26 First Setup Assistant Is Pure Black Screen (Cursor Only)
- **Cause**: Known macOS 26 issue without a loaded NVIDIA driver — Setup Assistant & LoginWindow cannot render, and NullMoth's installer cannot run offline inside Recovery.
- **Verified Two-Stage Solution** (kit included in `installer/recovery-kit/`):
  1. Boot into **Recovery 26.7.3 → Utilities → Terminal** and run `bash /Volumes/<Vol>/RecoveryKit/finish-setup.sh` to create a temporary admin account (`temp`), write `.AppleSetupDone`, and enable auto-login.
  2. Reboot straight to the desktop, install **NullMoth `3.4.1`** via `1401`, approve the kext in **System Settings → Privacy & Security**, reboot, and verify Metal acceleration.
  3. (With FileVault OFF) Return to Recovery and run `bash /Volumes/<Vol>/RecoveryKit/reset-to-setup.sh` (v2) to remove the temporary account while preserving NullMoth & `KextPolicy`, letting you complete the real Setup Assistant **with full GPU acceleration** (final account still gets UID `501`).

## Pitfall 6: First Boot After NullMoth Install Pauses at `RTC: Only single RAM bank (128 bytes)`
- **Cause**: Immediately precedes `[ PCI configuration begin ]` and `NVRM` GSP takeover of RTX 5060/5070; first load normally pauses 1–2 minutes while early text FB stops refreshing.
- **Fix**: Ensure BIOS MUX is set to **Discrete**, wait a full 2 minutes, and keep **`NullMothSafe.efi`** in `EFI/OC/Tools/` (or temporarily add `-nvrmnogo` to `boot-args`) for instant recovery if genuinely hung.

## Pitfall 7: `dscl -delete` Fails with `-14120 (eDSPermissionError)` in macOS 26 Recovery
- **Cause**: macOS 26 Recovery's `opendirectoryd` denies offline `dscl -delete` on `dslocal`.
- **Fix**: [`installer/recovery-kit/reset-to-setup.sh`](../installer/recovery-kit/reset-to-setup.sh) (v2) falls back to directly removing `$NODE/users/<user>.plist` and stripping the user from `$NODE/groups/admin.plist` via `PlistBuddy`, while keeping `AuxiliaryKernelExtensions.kc`, `/Library/NullMoth`, and `KextPolicy` untouched.

## Pitfall 8: Internal ESP Backup Lock (`BCD`), OpenCore Menu Loop & Missing `NullMothSafe.efi`
- **Symptoms**:
  1. Windows locks `\EFI\Microsoft\Boot\BCD`, making naive `Compress-Archive` / `robocopy` backups fail.
  2. Replacing `bootmgfw.efi` with OpenCore + using `BlessOverride` shows a looping `Windows` icon (re-enters OpenCore) and a generic gray `NO NAME` disk for `bootmgfw-orig.efi`.
  3. `1401` emergency entries fail if `EFI/OC/Tools/NullMothSafe.efi` is missing.
- **Fix (now automated in our Windows GUI Wizard)**:
  1. Back up BCD with `bcdedit /export BCD.bak`, then back up the rest of `EFI\` via `robocopy /XF BCD BCD.LOG*`.
  2. Write plain ASCII `Disabled` (no BOM) into `\EFI\Microsoft\Boot\.contentVisibility` and `\EFI\BOOT\.contentVisibility`, clear `Misc → BlessOverride`, and add an exact UEFI DevicePath `Misc → Entries` item (`Name = Windows`, `Flavour = Windows`, `Auxiliary = False`) pointing to `\EFI\Microsoft\Boot\bootmgfw-orig.efi`.
  3. Install official `NullMothSafe.efi` (`29,184 B`, SHA-256 `54f03812a91bed6ec7ad755554c520316443c8e08f755d25420f289cb2e9d734`) into `EFI/OC/Tools/`.

## Pitfall 9: Windows + macOS Dual-Boot 8-Hour Clock Drift
- See [`DUALBOOT-TIMEZONE.md`](DUALBOOT-TIMEZONE.md) or click **"Fix 8-Hour Dual-Boot Clock"** inside the Windows GUI Toolbox.

---

<a id="简体中文"></a>

# macOS 26.7.3 (Tahoe) 安装、首启与 ESP 部署踩坑全记录

> 本文记录 HP OMEN 16 (`8F06`，Ryzen 9 9955HX + RTX 5060 Laptop + MT7925) 从制作在线恢复盘、完成安装、处理无加速黑屏、安装 `NullMoth v3.4` 显卡驱动到迁移硬盘 ESP 引导的 **全部真实踩坑、定位证据与已验证解法**。
>
> 以上全部 9 项避坑措施均已内置整合至本仓库全新的 **Windows / macOS 图形化避坑向导**（[`installer/`](../installer/README.md)）。

## 坑 1：`1401 v3.3.0` 构建 EFI 反复因 SHA-256 不一致失败

- **现象**：在 Windows 运行 `1401 v3.3.0` 构建 macOS 26 EFI 连续失败，报错 `DownloadError: AMD Vanilla Patches does not match the checked version 1401 pins (SHA-256 differs)`。
- **根因**：`1401 v3.3.0` 内部 `p1401/downloads.py:215` 发送了 `Accept-Encoding: gzip, deflate`，但使用原生 `urllib.request.urlopen()` 未自动解压，导致 `kernel_patches.py` 对 `1,939 B` 的 gzip 压缩流计算哈希（`fc79d918...`），与 `21,290 B` 明文预期值（`dc147342...`）不匹配（该 bug 已在 `1401 v3.4` 中修复）。
- **已验证解法**：
  - 使用本仓库图形化向导构建 OpenCore `1.0.9` + `laobamac/AMD_Vanilla@a174cca8`（16 核 `0x10` + AM5 `IOPCIIsHotplugPort=True` + Tahoe `probeBusGated`）+ 最新实测 kext；或升级到 `1401 v3.4` 及以上版本。

## 坑 2：Windows 11 下对可移动 U 盘直接格式化 GPT ESP 报错

- **现象**：
  1. `diskpart` 在 `clean` 后的可移动 U 盘（RMB=1）上执行 `create partition efi` + `format fs=fat32 quick` 报错：`Virtual Disk Service error: 移动媒体不支持此操作`（退出码 `-2147211942`）。
  2. PowerShell 中将 `Set-Partition -GptType ... -NewDriveLetter S` 写在同一条命令里报错：`AmbiguousParameterSet`。
- **根因**：Windows VDS 禁止直接格式化标记为 GPT ESP（`{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}`）的可移动介质分区；且 `Set-Partition` 的 `-GptType` 与 `-NewDriveLetter` 属于不同参数集。
- **已验证解法**：
  1. 先按普通基础数据分区（`{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}`）创建并格式化 `FAT32`，完成 `EFI\` 写入与 `Write-VolumeCache` 刷盘；
  2. 移除临时盘符后，再单独调用 `Set-Partition -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'` 无损切换为标准 UEFI ESP；
  3. 后续挂载隐藏 ESP 必须分两步调用 `Set-Partition`。已封装至 Windows 图形向导工具箱及 [`tools/windows/toggle-usb-esp.ps1`](../tools/windows/toggle-usb-esp.ps1)。

## 坑 3：进入 Recovery 恢复页面没有原生 Wi-Fi 列表

- **现象**：U 盘顺利引导进入 macOS Recovery，但右上角没有原生 Wi-Fi 菜单。
- **根因**：实测苹果 `osrecovery.apple.com` 当前对多款 SMBIOS 返回的底座对应 `26.6.2 / 25G83`，早于 `WTLWirelessNative 0.15.5` 原生菜单要求的 `25G241 / 25G332 / 25G342`。联网后仍会下载安装正式版 **`26.7.3 (25G342)`**。
- **已验证解法**：
  - 将 `installer/recovery-kit/WTLWireless/` 放在 U 盘**可见的 `FAT32` 基础数据分区**（不要只放隐藏 ESP，Recovery 不会自动挂载 ESP）。
  - 在 Recovery 顶部菜单 **实用工具 → 终端** 执行：
    ```bash
    bash /Volumes/<数据卷名>/RecoveryKit/WTLWireless/recovery-wifi.sh
    ```
    （或直接插网线走 `RealtekRTL8111 3.0.0`）。若热重启后提示 `WTLWireless is not loaded`，完全关机断电几秒再冷启动。

## 坑 4：系统安装完成后选 macOS 直接重启进 Windows 且看不到报错

- **现象**：三阶段安装完成后，在 OpenCore 选 macOS 很快黑屏重启并被惠普固件带回 Windows。
- **已验证解法**：临时在 `boot-args` 开头加入 `-v`（确保 `boot-args` 已登记在 `NVRAM -> Delete`）并冷启，配合 `ApplePanic=True` 与 [`tools/windows/grab-oc-logs.ps1`](../tools/windows/grab-oc-logs.ps1) 提取日志。

## 坑 5：macOS 26 进入首次设置向导全黑，只有鼠标光标可移动

- **现象**：屏幕全黑，仅鼠标光标可流畅移动，无任何界面元素。
- **根因**：macOS 26 在尚未安装 NVIDIA 驱动时无法绘制首次设置向导和登录窗口，且 NullMoth 安装脚本不能在 Recovery 中离线强装。
- **已验证解法（两段式，工具位于 `installer/recovery-kit/`）**：
  1. 进 Recovery 终端运行 `bash /Volumes/<卷名>/RecoveryKit/finish-setup.sh`，建临时管理员账号并自动登录；
  2. 重启直接进桌面安装 **NullMoth `3.4.1`**，在「隐私与安全性」批准扩展并重启确认 Metal 加速生效；
  3. 确认未开 FileVault 后回 Recovery 运行 `bash /Volumes/<卷名>/RecoveryKit/reset-to-setup.sh`（v2），删掉临时账号但完整保留驱动与 `KextPolicy`，下次开机**带着完整 RTX 50 加速**走完全新设置向导（正式账号仍拿 UID `501`）。

## 坑 6：装完 NullMoth 首启卡在 `RTC: Only single RAM bank (128 bytes)`

- **原因与处置**：该行紧接着就是 `[ PCI configuration begin ]` 与 `NVRM` 接管 RTX 50；首次加载驱动会停顿 1–2 分钟且早期文本帧缓冲不再刷新，容易误以为死机。请确保 BIOS 设为**独显直连**并耐心等满 2 分钟；如真卡死，可临时加 `-nvrmnogo` 或使用 `EFI/OC/Tools/NullMothSafe.efi` 急救项。

## 坑 7：Recovery 中执行 `dscl -delete` 删临时账号报 `-14120 (eDSPermissionError)`

- **根因**：macOS 26 Recovery 的 `opendirectoryd` 对离线 `dslocal` 的 `dscl -delete` 返回权限拒绝。
- **已验证解法**：[`installer/recovery-kit/reset-to-setup.sh`](../installer/recovery-kit/reset-to-setup.sh)（v2）在 `dscl -delete` 失败时直接以 Recovery `root` 删除 `$NODE/users/<user>.plist`，并用 `PlistBuddy` 清理 `$NODE/groups/admin.plist`，全程不动 `AuxiliaryKernelExtensions.kc`、`/Library/NullMoth` 与 `KextPolicy`。

## 坑 8：HP 8F06 硬盘 ESP 迁移、OpenCore 选单套娃与急救工具缺失

- **现象**：
  1. Windows 独占锁定 `\EFI\Microsoft\Boot\BCD`，导致普通备份失败；
  2. HP `bootmgfw.efi` 占位配合 `BlessOverride` 会出现套娃 `Windows` 图标与灰盘 `NO NAME`；
  3. 缺少 `EFI/OC/Tools/NullMothSafe.efi` 导致 `1401` 急救项不可用。
- **已验证解法（已自动化集成至 Windows 图形向导）**：
  1. 先用 `bcdedit /export BCD.bak` 备份 BCD，再用 `robocopy /XF BCD BCD.LOG*` 完整备份 `EFI\`；
  2. 向 `\EFI\Microsoft\Boot\.contentVisibility` 与 `\EFI\BOOT\.contentVisibility` 写入无 BOM 纯文本 `Disabled`，清空 `Misc -> BlessOverride`，在 `Misc -> Entries` 写入精确 UEFI DevicePath 指向 `\EFI\Microsoft\Boot\bootmgfw-orig.efi`（`Name = Windows`、`Flavour = Windows`、`Auxiliary = False`）；
  3. 补齐官方 `NullMothSafe.efi`（`29,184 B`，SHA-256 `54f03812a91bed6ec7ad755554c520316443c8e08f755d25420f289cb2e9d734`）至 `EFI/OC/Tools/`。

## 坑 9：双系统下 Windows 时间差 8 小时与网络对时失败

- 详见 [`DUALBOOT-TIMEZONE.md`](DUALBOOT-TIMEZONE.md)，或直接在 Windows 图形向导「双系统避坑工具箱」中一键修复。
