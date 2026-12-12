[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Key OpenCore `config.plist` Reference Snippets

Copy into the matching sections of `config.plist` if configuring manually (**always back up your EFI first**). All golden baseline settings are already pre-configured in [`boards/8F06/EFI/OC/config.plist`](../boards/8F06/EFI/OC/config.plist).

## 1. NVRAM: `boot-args` Must Also Be Listed Under `Delete`

OpenCore's `NVRAM → Add` only writes keys that do **not** already exist in NVRAM; otherwise logs show `OCVAR: Setting NVRAM ...:boot-args - ignored, exists`. Always list `boot-args` (and Bluetooth NVRAM keys) under `NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82` so updates take effect.

## 2. DeviceProperties: Audio Layout (`layout-id = 11`)

Add `layout-id = 11` (integer) under `PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x6)` for Realtek ALC245 (supported layouts: `11` / `12` / `13`; `11` verified on 8F06).

## 3. Kernel → Add: Audio (`AppleALC` + `SimpleHDA`)

`Lilu` must precede `AppleALC`, and `AppleALC` must precede `SimpleHDA` (`MinKernel: 25.0.0`, Darwin 25 = macOS 26). Note: NullMoth 2.7+ ships `NMXAudio` which takes over ALC245 output directly.

## 4. Wi-Fi + Bluetooth: `WTLWireless` Bundle Order

From `WTLWireless 0.15.0+`, Wi-Fi, Native Menu, and Bluetooth firmware are bundled in one kext — remove legacy `MtkWlan` / `MtkWlanNative` / `MtkBt` entries and inject in exact order:
`WTLWireless.kext` → `WTLWireless.kext/Contents/PlugIns/WTLWirelessNative.kext` (`MinKernel 25.0.0`) → `WTLWireless.kext/Contents/PlugIns/WTLWirelessBt.kext` (`MinKernel 21.0.0`) → `BlueToolFixup.kext` → `LegionBtFix.kext` → `BtLeDlFix.kext` → `BtRpaFix.kext`.

## 5. Battery AC Status (`SSDT-AC.aml`)

Enable `SSDT-AC.aml` under `ACPI → Add` and add `_PSR → XPSR` (`X1BTUg==` → `WFBTUg==`) + `_Q20 → XQ20` (`X1EyMA==` → `WFEyMA==`) renames under `ACPI → Patch`.

## 6. HP 8F06 Windows Dual-Boot (`BlessOverride`)

Keep `Misc → Entries` empty and add `\EFI\Microsoft\Boot\bootmgfw-orig.efi` to `Misc → BlessOverride`, after backing up stock Windows `bootmgfw.efi` to `bootmgfw-orig.efi` and placing OpenCore `BOOTx64.efi` at `EFI/Microsoft/Boot/bootmgfw.efi` (automated by the Windows GUI wizard's **HP 8F06 Firmware Compatibility Mode**).

---

<a id="简体中文"></a>

# 关键配置片段

直接复制到 `config.plist` 对应位置。**改之前先备份。**（注：本仓库 [`boards/8F06/EFI/OC/config.plist`](../boards/8F06/EFI/OC/config.plist) 已完整预置全部最新基线参数。）

## 1. NVRAM：boot-args 必须同时进 Delete

`config.plist → NVRAM`

```xml
<key>7C436110-AB2A-4BBB-A880-FE41995C9F82</key>
<dict>
    <key>boot-args</key>
    <string>-v debug=0x100 keepsyms=1 -amfipassbeta -vi2c-force-polling revpatch=sbvmm,cpuname nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 gfxrst=4 mtkfe=native mtknativeif=1 nvrmacpibl=1 nvfbhidpi=1 nvfbhdr=1 nvfbdsr=1 mtkawdl=1</string>
    <key>bluetoothExternalDongleFailed</key>
    <data>AA==</data>
    <key>bluetoothInternalControllerInfo</key>
    <data>AAAAAAAAAAAAAAAAAAA=</data>
</dict>
```

`NVRAM → Delete → 7C436110-AB2A-4BBB-A880-FE41995C9F82`：

```xml
<array>
    <string>boot-args</string>
</array>
```

> **为什么**：OpenCore 的 `NVRAM → Add` 只写"不存在"的键。如果 NVRAM 里已经有旧值，日志会出现 `OCVAR: Setting NVRAM ...:boot-args - ignored, exists`，你的新参数永远不生效。必须在 `Delete` 里登记同名键，OC 才会先删再写。

## 2. DeviceProperties：音频 layout

```xml
<key>DeviceProperties</key>
<dict>
    <key>Add</key>
    <dict>
        <key>PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x6)</key>
        <dict>
            <key>layout-id</key>
            <integer>11</integer>
        </dict>
    </dict>
</dict>
```

> ALC245 可用的 layout 只有 11 / 12 / 13，本机 11 正常。

## 3. Kernel → Add：音频（顺序不能错）

`Lilu` 必须在前，`AppleALC` 在 `SimpleHDA` 之前。

```xml
<dict>
    <key>Arch</key>            <string>Any</string>
    <key>BundlePath</key>      <string>AppleALC.kext</string>
    <key>Comment</key>         <string>AppleALC 1.9.9: layout 11 (ALC245)</string>
    <key>Enabled</key>         <true/>
    <key>ExecutablePath</key>  <string>Contents/MacOS/AppleALC</string>
    <key>MaxKernel</key>       <string></string>
    <key>MinKernel</key>       <string></string>
    <key>PlistPath</key>       <string>Contents/Info.plist</string>
</dict>
<dict>
    <key>Arch</key>            <string>x86_64</string>
    <key>BundlePath</key>      <string>SimpleHDA.kext</string>
    <key>Comment</key>         <string>SimpleHDA 1.0.0: restore AppleHDA on Tahoe</string>
    <key>Enabled</key>         <true/>
    <key>ExecutablePath</key>  <string>Contents/MacOS/SimpleHDA</string>
    <key>MaxKernel</key>       <string>25.99.99</string>
    <key>MinKernel</key>       <string>25.0.0</string>
    <key>PlistPath</key>       <string>Contents/Info.plist</string>
</dict>
```

> `MinKernel 25.0.0` 是 **Darwin 内核版本**（macOS 26 = Darwin 25），不是 macOS 版本号。

## 4. Wi-Fi + 蓝牙：`WTLWireless` 三条（0.15.0+）

0.15.0 起 Wi-Fi 与蓝牙合并成一个包，旧的三条（`MtkWlan` / `MtkWlanNative` / `MtkBt`）要一起删掉。

```xml
<!-- 顺序：WTLWireless → WTLWireless.Native → WTLWireless.Bt -->
<dict><key>Arch</key><string>x86_64</string>
<key>BundlePath</key><string>WTLWireless.kext</string>
<key>Comment</key><string>WTLWireless: MediaTek MT7925 Wi-Fi driver</string>
<key>Enabled</key><true/>
<key>ExecutablePath</key><string>Contents/MacOS/WTLWireless</string>
<key>MaxKernel</key><string></string><key>MinKernel</key><string></string>
<key>PlistPath</key><string>Contents/Info.plist</string></dict>

<dict><key>Arch</key><string>x86_64</string>
<key>BundlePath</key><string>WTLWireless.kext/Contents/PlugIns/WTLWirelessNative.kext</string>
<key>Comment</key><string>WTLWireless: the macOS Wi-Fi menu, needs boot-args mtkfe=native mtknativeif=1</string>
<key>Enabled</key><true/>
<key>ExecutablePath</key><string>Contents/MacOS/WTLWirelessNative</string>
<key>MaxKernel</key><string>25.99.99</string><key>MinKernel</key><string>25.0.0</string>
<key>PlistPath</key><string>Contents/Info.plist</string></dict>

<dict><key>Arch</key><string>x86_64</string>
<key>BundlePath</key><string>WTLWireless.kext/Contents/PlugIns/WTLWirelessBt.kext</string>
<key>Comment</key><string>WTLWireless: MT7925 Bluetooth firmware loader (with BlueToolFixup)</string>
<key>Enabled</key><true/>
<key>ExecutablePath</key><string>Contents/MacOS/WTLWirelessBt</string>
<key>MaxKernel</key><string></string><key>MinKernel</key><string>21.0.0</string>
<key>PlistPath</key><string>Contents/Info.plist</string></dict>
```

> 插件不能单独拿出来放 `Kexts/`：`BundlePath` 必须是上面那种「主体包内的相对路径」，而且主体条目要排在插件条目之前。其后依次接 `BlueToolFixup.kext`、`LegionBtFix.kext`、`BtLeDlFix.kext`、`BtRpaFix.kext`。

## 5. 电池：ACPI 补丁

```xml
<!-- ACPI → Add -->
<dict><key>Comment</key><string>SSDT-AC.aml</string>
<key>Enabled</key><true/><key>Path</key><string>SSDT-AC.aml</string></dict>

<!-- ACPI → Patch -->
<dict><key>Comment</key><string>_PSR to XPSR rename - requires SSDT-AC.aml</string>
<key>Enabled</key><true/><key>Count</key><integer>1</integer>
<key>Find</key><data>X1BTUg==</data>          <!-- "_PSR" -->
<key>Replace</key><data>WFBTUg==</data></dict>  <!-- "XPSR" -->

<dict><key>Comment</key><string>_Q20 to XQ20 rename - requires SSDT-AC.aml</string>
<key>Enabled</key><true/><key>Count</key><integer>1</integer>
<key>Find</key><data>X1EyMA==</data>          <!-- "_Q20" -->
<key>Replace</key><data>WFEyMA==</data></dict>  <!-- "XQ20" -->
```

## 6. Windows 引导

```xml
<!-- Misc → Entries 必须是空数组 -->
<key>Entries</key>
<array/>

<!-- Misc → BlessOverride -->
<key>BlessOverride</key>
<array>
    <string>\EFI\Microsoft\Boot\bootmgfw-orig.efi</string>
</array>
```

配合文件操作（Windows 图形向导的「HP 8F06 固件强制兼容模式」会自动完成）：

```
EFI/Microsoft/Boot/bootmgfw.efi        ← 替换成 OpenCore 的 BOOTx64.efi（24576 字节）
EFI/Microsoft/Boot/bootmgfw-orig.efi   ← 原版 Windows 引导器（约 3 MB）
```
