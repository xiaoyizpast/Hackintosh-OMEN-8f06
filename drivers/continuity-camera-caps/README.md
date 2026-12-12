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
