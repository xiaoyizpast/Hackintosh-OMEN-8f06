# S5UsbKill — stop macOS from powering back on after shutdown


> **Prebuilt binary:** [`S5UsbKill-1.0.0.zip`](https://github.com/Game-5040/s5usbkill-macos/releases/download/v1.0.0/S5UsbKill-1.0.0.zip) — the built kext, no Xcode needed.

**English** | [简体中文](README.zh-CN.md)

A small Lilu-free kext for Hackintosh laptops whose machine **powers off and then switches itself back on 1–2 seconds later** when a USB device is attached. It does at shutdown time what Windows' USBXHCI driver does: tells every xHCI controller "no wake, go to D3hot".

Tested on: **HP OMEN 16-ap1xxx (board `8F06`), AMD Ryzen 9 9955HX, macOS 26.7.x, OpenCore 1.0.8**.

| | |
|---|---|
| Symptom | Shut down with a mouse / USB stick plugged in → screen goes black, power LED off, then the machine starts again by itself. Unplug the USB device and shutdown is clean. |
| Cause | The firmware arms xHCI wake sources (PME) and macOS never disarms them, because the ACPI `_PTS` path that should do it is not executed on this firmware. |
| Fix | `S5UsbKill.kext` runs a hook on `systemWillShutdown` and clears PME + puts the controllers into D3hot. |
| Result | Shutdown stays off with USB devices attached; reboot still works. |

## Why the ACPI route does not work

I tried the "correct" ACPI fixes first, and proved they are dead code on this machine:

| Attempt | What it did | Result |
|---|---|---|
| SSDT overriding `_PTS` | Clear `PMEE`, write `PME_Status`, set PMCSR to D3hot for all xHCI | no effect |
| GPE0 enable bits | Enable/disable bits for GPE `0x19`/`0x1A` (xHCI PME) | no effect |
| Bridge `_PRW` | Change the root port's wake GPE level from 3 to 0 | no effect |
| `Sleep(2000)` ×4 inside `_PTS` | Deliberately slow down shutdown **if** `_PTS` ran | shutdown was just as fast as before |

The last row is the important one: **macOS never calls `_PTS` when it powers off**, so every ACPI-side write was a no-op. That is why this is a kext.

`docs/FINDINGS.md` has the full evidence trail.

## How it works

1. `IOService` matches the three xHCI devices by PCI name (`pci1022,15b6`, `pci1022,15b7`, `pci1022,15b8`) with a **private `IOMatchCategory`** — without that it fights `AppleUSBXHCI` for the default category and takes the keyboard down with it.
2. In `start()` it joins the power management tree:

   ```cpp
   PMinit();
   provider->joinPMtree(this);
   registerPowerDriver(this, pmStates, 2);
   setProperty("pmTree", kOSBooleanTrue);
   ```

3. On power off, IOKit sends `systemWillShutdown` to services **in the PM tree** — that is the whole trick. `registerSleepWakeInterest` alone is *not* called for power off (verified: the hook never ran, shutdown was instant).
4. `systemWillShutdown` walks the PCI registry, finds every xHCI device and clears its wake configuration:
   - `killMode = 1` (default): clear `PME_En`, write 1 to `PME_Status`, set `PMCSR` to D3hot;
   - `killMode = 2`: additionally stop the controller (`USBCMD.RS = 0`), set port `PLS = Disabled`, clear `PP`.

Mode 1 was enough on this machine; mode 2 is there for boards where the controller itself needs to be quiet.

## Install

### 1. Build (Command Line Tools only — no Xcode)

```bash
cd kext
./build.sh
```

The build script compiles the sources with `-fapple-kext`, links with `ld -r … -kext`, then **checks that `_kmod_info` is present** — OpenCore refuses to inject a kext without it (`OC: Prelinked injection … - Invalid Parameter`), and Apple's linker normally generates that symbol for you.

### 2. Put it into OpenCore

```bash
cp -R kext/S5UsbKill.kext /Volumes/SYSTEM/EFI/OC/Kexts/
```

and add this entry to `Kernel → Add`:

```xml
<dict>
    <key>Arch</key><string>Any</string>
    <key>BundlePath</key><string>S5UsbKill.kext</string>
    <key>Comment</key><string>Shutdown: power down xHCI wake (fix reboot-on-shutdown)</string>
    <key>Enabled</key><true/>
    <key>ExecutablePath</key><string>Contents/MacOS/S5UsbKill</string>
    <key>MaxKernel</key><string></string>
    <key>MinKernel</key><string>25.0.0</string>
    <key>PlistPath</key><string>Contents/Info.plist</string>
</dict>
```

`kext/install.sh` does both steps for you (it backs up `config.plist`, runs `plutil -lint`, and runs `ocvalidate` if it is on `PATH`):

```bash
sudo bash kext/install.sh          # install, killMode = 1
sudo bash kext/install.sh 2        # install, killMode = 2
sudo bash kext/install.sh status
sudo bash kext/install.sh uninstall
```

Reboot afterwards.

## Verify

```bash
# 1. did the kext load and join the power tree?
ioreg -rc S5UsbKill | grep -E "pmTree|pmInterest|killMode|state"

# 2. did the hook actually run?
#    shut down once (with a USB device plugged in), then boot and run:
ioreg -l -w0 | grep -i s5usbkill-ran
```

`s5usbkill-ran` is written at the moment the hook fires, so it only appears **after** a shutdown + boot cycle. `pmInterest = registered` is the prerequisite for being called at all.

`kext/check-ran.sh` prints both, plus which build is installed. `kext/diag.sh` is the "why is it not loading" script (config entry, kext files, loaded state, recent OpenCore log lines).

## Uninstall

```bash
sudo bash kext/install.sh uninstall
```

or remove the kext folder and the `Kernel → Add` entry by hand.

## Notes and limits

- `MinKernel` is `25.0.0` (Darwin) — macOS 26. Lower it if you use it on an older system.
- A whole-config restore (switching OpenCore builds, rolling back an EFI backup) removes the `Kernel → Add` entry, and the machine starts powering on again. That is not the kext breaking; re-run `install.sh`.
- The hook is a "best effort" power-off path: if it is not called, nothing is harmed, shutdown just behaves as before.
- Tested on one machine. The mechanism is generic for xHCI (PCI IDs are just the two extra entries in `IONameMatch`), but the ports-off sequence in mode 2 is hardware specific.

## Related

- Microphone driver for the same laptop: [acp6x-pdm-macos](https://github.com/Game-5040/acp6x-pdm-macos)
- Full write-up of this machine's macOS 26 setup: [hackintosh-hp-8f06-macos26](https://github.com/Game-5040/hackintosh-hp-8f06-macos26)

## License

MIT. See [LICENSE](LICENSE).
