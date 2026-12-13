#!/usr/bin/env python3
"""HP OMEN 16 (8F06) Multi-OS Detector & OpenCore Misc.Entries Builder

Scans all physical disks on macOS, detects installed operating systems:
  - macOS (APFS System volumes — natively discovered by OpenCore)
  - Windows (prefers HP 8F06 bootmgfw-orig.efi, or verifies stock bootmgfw.efi is NOT OpenCore)
  - Linux (Ubuntu, Fedora, Debian, Arch, Manjaro, openSUSE, Pop!_OS, NixOS, systemd-boot, rEFInd, GRUB)

Derives byte-exact UEFI DevicePaths (PciRoot/Pci/NVMe|Sata/HD(...)/\\EFI\\...)
directly from macOS IORegistry (no external tools required), and safely merges
detected boot entries into OpenCore config.plist without ever dropping existing
user entries or creating OpenCore menu loops.

Usage:
  python3 detect-os-entries.py --scan [--mount-esp] [--json]
  python3 detect-os-entries.py --apply-config /Volumes/.../EFI/OC/config.plist [--mount-esp]
"""
from __future__ import annotations

import argparse
import json
import os
import plistlib
import subprocess
import sys
from pathlib import Path

LINUX_CANDIDATES = [
    ("Ubuntu",   "Ubuntu:Linux", ["EFI/ubuntu/shimx64.efi", "EFI/ubuntu/grubx64.efi"]),
    ("Fedora",   "Fedora:Linux", ["EFI/fedora/shimx64.efi", "EFI/fedora/grubx64.efi"]),
    ("Debian",   "Debian:Linux", ["EFI/debian/shimx64.efi", "EFI/debian/grubx64.efi"]),
    ("Arch Linux", "Arch:Linux", ["EFI/arch/grubx64.efi", "EFI/GRUB/grubx64.efi"]),
    ("Manjaro",  "Manjaro:Linux", ["EFI/Manjaro/grubx64.efi"]),
    ("openSUSE", "OpenSUSE:Linux", ["EFI/opensuse/shimx64.efi", "EFI/opensuse/grubx64.efi"]),
    ("Pop!_OS",  "Linux", ["EFI/Pop_OS/systemd-bootx64.efi"]),
    ("NixOS",    "Linux", ["EFI/nixos/grubx64.efi"]),
    ("Linux (systemd-boot)", "Linux", ["EFI/systemd/systemd-bootx64.efi"]),
    ("rEFInd",   "Linux", ["EFI/refind/refind_x64.efi"]),
]


def is_opencore_efi(path: Path) -> bool:
    """Detect whether an .efi binary is OpenCore (BOOTx64.efi / OpenCore.efi) to prevent menu loops."""
    try:
        size = path.stat().st_size
        if size < 120_000:
            # OpenCore BOOTx64.efi is ~24–55 KB; Microsoft bootmgfw.efi is ~1.5–3.5 MB
            return True
        data = path.read_bytes()
        if b"O\x00p\x00e\x00n\x00C\x00o\x00r\x00e" in data or b"OpenCore" in data:
            return True
        return False
    except Exception:
        return True


def load_ioreg_tree() -> list | dict:
    raw = subprocess.check_output(["ioreg", "-a", "-p", "IOService", "-l"])
    return plistlib.loads(raw)


def find_chain(obj, bsd_name: str, path=None):
    if path is None:
        path = []
    if isinstance(obj, dict):
        cur = path + [obj]
        if obj.get("BSD Name") == bsd_name:
            return cur
        for child in obj.get("IORegistryEntryChildren", []):
            res = find_chain(child, bsd_name, cur)
            if res:
                return res
    elif isinstance(obj, list):
        for item in obj:
            res = find_chain(item, bsd_name, path)
            if res:
                return res
    return None


def derive_uefi_partition_path(tree, bsd_slice: str) -> str | None:
    """Derive exact UEFI DevicePath prefix up to HD(part,GPT,UUID,startLBA,sizeLBA)."""
    chain = find_chain(tree, bsd_slice)
    if not chain:
        return None
    segs: list[str] = []
    for n in chain:
        name = n.get("IORegistryEntryName", "")
        cls = n.get("IOObjectClass", "")
        loc = n.get("IORegistryEntryLocation", "")
        if cls == "IOACPIPlatformDevice" and (
            name.startswith("PCI") or n.get("name") in (b"PCI0\x00", b"PC00\x00")
        ):
            uid = n.get("acpi-uid", 0)
            if isinstance(uid, bytes):
                uid = int.from_bytes(uid, "little")
            segs.append(f"PciRoot(0x{uid:X})")
        elif cls == "IOPCIDevice" and loc:
            parts = loc.split(",")
            try:
                dev = int(parts[0], 16)
                fn = int(parts[1], 16) if len(parts) > 1 else 0
                segs.append(f"Pci(0x{dev:X},0x{fn:X})")
            except ValueError:
                pass
        elif "IONVMeBlockStorageDevice" in cls:
            nsid = n.get("NamespaceID", 1)
            eui = n.get("NamespaceUUID", 0)
            if isinstance(eui, int):
                b = (eui & 0xFFFFFFFFFFFFFFFF).to_bytes(8, "big")
            elif isinstance(eui, bytes):
                b = eui[:8].ljust(8, b"\x00")
            else:
                b = b"\x00" * 8
            eui_str = "-".join(f"{x:02X}" for x in b)
            segs.append(f"NVMe(0x{nsid:X},{eui_str})")
        elif "IOAHCIBlockStorageDevice" in cls or "AppleAHCIDiskDriver" in cls:
            port = n.get("Port Number", 0)
            segs.append(f"Sata(0x{int(port):X},0xFFFF,0x0)")
        elif cls == "IOMedia" and n.get("BSD Name") == bsd_slice:
            blk = int(n.get("Preferred Block Size", 512) or 512)
            base = int(n.get("Base", 0) or 0)
            size = int(n.get("Size", 0) or 0)
            pid = int(n.get("Partition ID", 1) or 1)
            uuid = str(n.get("UUID", "")).upper()
            if not uuid:
                return None
            segs.append(f"HD({pid},GPT,{uuid},0x{base // blk:X},0x{size // blk:X})")
    if not segs or not segs[-1].startswith("HD("):
        return None
    return "/".join(segs)


def get_diskutil_info(dev: str) -> dict:
    try:
        return plistlib.loads(subprocess.check_output(["diskutil", "info", "-plist", dev]))
    except Exception:
        return {}


def detect_macos_volumes() -> list[dict]:
    found = []
    # Current running macOS
    try:
        ver = subprocess.check_output(["sw_vers", "-productVersion"], text=True).strip()
        bld = subprocess.check_output(["sw_vers", "-buildVersion"], text=True).strip()
        root_info = get_diskutil_info("/")
        vol_name = root_info.get("VolumeName", "macOS")
        found.append({
            "os": "macOS",
            "name": f"{vol_name} ({ver} / {bld})",
            "kind": "macos",
            "source": root_info.get("DeviceIdentifier", "/"),
            "uefi_path": "(OpenCore APFS 自动原生发现 / Auto-discovered by OpenCore)",
            "needs_custom_entry": False,
            "entry": None,
        })
    except Exception:
        pass

    # Additional mounted macOS volumes under /Volumes
    vols = Path("/Volumes")
    if vols.is_dir():
        for child in sorted(vols.iterdir()):
            if child.is_symlink() or not child.is_dir():
                continue
            sv = child / "System/Library/CoreServices/SystemVersion.plist"
            if sv.is_file():
                try:
                    p = plistlib.loads(sv.read_bytes())
                    ver = p.get("ProductVersion", "?")
                    bld = p.get("ProductBuildVersion", "?")
                    found.append({
                        "os": "macOS",
                        "name": f"{child.name} ({ver} / {bld})",
                        "kind": "macos",
                        "source": str(child),
                        "uefi_path": "(OpenCore APFS 自动原生发现 / Auto-discovered by OpenCore)",
                        "needs_custom_entry": False,
                        "entry": None,
                    })
                except Exception:
                    pass
    return found


def scan_all_operating_systems(mount_esp: bool = False) -> dict:
    tree = load_ioreg_tree()
    dlist = plistlib.loads(subprocess.check_output(["diskutil", "list", "-plist"]))

    results: list[dict] = []
    results.extend(detect_macos_volumes())

    temp_mounted: list[str] = []
    seen_paths: set[str] = set()

    try:
        for disk in dlist.get("AllDisksAndPartitions", []):
            if disk.get("Content") != "GUID_partition_scheme":
                continue
            for part in disk.get("Partitions", []):
                dev = part.get("DeviceIdentifier", "")
                if not dev or part.get("Content") != "EFI":
                    continue
                info = get_diskutil_info(dev)
                mnt = info.get("MountPoint", "")
                if not mnt and mount_esp:
                    rc = subprocess.run(["diskutil", "mount", dev], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    if rc.returncode == 0:
                        info = get_diskutil_info(dev)
                        mnt = info.get("MountPoint", "")
                        if mnt:
                            temp_mounted.append(dev)
                if not mnt or not os.path.isdir(mnt):
                    continue

                part_uefi = derive_uefi_partition_path(tree, dev)
                if not part_uefi:
                    continue
                mnt_p = Path(mnt)

                # 1. Detect Windows (prefer bootmgfw-orig.efi for HP 8F06 shim; else verify stock bootmgfw.efi)
                win_orig = mnt_p / "EFI/Microsoft/Boot/bootmgfw-orig.efi"
                win_std = mnt_p / "EFI/Microsoft/Boot/bootmgfw.efi"
                win_rel = None
                win_comment = ""
                if win_orig.is_file() and not is_opencore_efi(win_orig):
                    win_rel = r"\EFI\Microsoft\Boot\bootmgfw-orig.efi"
                    win_comment = "Windows (original bootmgfw-orig.efi)"
                elif win_std.is_file() and not is_opencore_efi(win_std):
                    win_rel = r"\EFI\Microsoft\Boot\bootmgfw.efi"
                    win_comment = "Windows (Microsoft Boot Manager)"

                if win_rel:
                    full_path = f"{part_uefi}/{win_rel}"
                    key = full_path.lower()
                    if key not in seen_paths:
                        seen_paths.add(key)
                        results.append({
                            "os": "Windows",
                            "name": "Windows",
                            "kind": "windows",
                            "source": f"{dev} ({mnt})",
                            "uefi_path": full_path,
                            "needs_custom_entry": True,
                            "entry": {
                                "Arguments": "",
                                "Auxiliary": False,
                                "Comment": win_comment,
                                "Enabled": True,
                                "Flavour": "Windows",
                                "Name": "Windows",
                                "Path": full_path,
                                "TextMode": False,
                            },
                        })

                # 2. Detect Linux distributions & bootloaders on this ESP
                for distro_name, flavour, rel_cands in LINUX_CANDIDATES:
                    chosen_rel = None
                    for rel in rel_cands:
                        cand = mnt_p / rel
                        if cand.is_file():
                            chosen_rel = "\\" + rel.replace("/", "\\")
                            break
                    if not chosen_rel:
                        continue
                    full_path = f"{part_uefi}/{chosen_rel}"
                    key = full_path.lower()
                    if key in seen_paths:
                        continue
                    seen_paths.add(key)
                    results.append({
                        "os": distro_name,
                        "name": distro_name,
                        "kind": "linux",
                        "source": f"{dev} ({mnt})",
                        "uefi_path": full_path,
                        "needs_custom_entry": True,
                        "entry": {
                            "Arguments": "",
                            "Auxiliary": False,
                            "Comment": f"{distro_name} (auto-detected)",
                            "Enabled": True,
                            "Flavour": flavour,
                            "Name": distro_name,
                            "Path": full_path,
                            "TextMode": False,
                        },
                    })
    finally:
        for dev in temp_mounted:
            subprocess.run(["diskutil", "unmount", dev], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # If no Windows/Linux was read from mounted ESPs (e.g. unmounted rootless preview),
    # detect Windows / Linux partitions from GPT table so the GUI can display them immediately.
    has_win = any(r.get("kind") == "windows" for r in results)
    has_lin = any(r.get("kind") == "linux" for r in results)
    for disk in dlist.get("AllDisksAndPartitions", []):
        if disk.get("Content") != "GUID_partition_scheme":
            continue
        parts = disk.get("Partitions", [])
        efi_part = next((p.get("DeviceIdentifier", "") for p in parts if p.get("Content") == "EFI"), "")
        efi_uefi = derive_uefi_partition_path(tree, efi_part) if efi_part else ""
        if not has_win and any(p.get("Content") in ("Microsoft Reserved", "Windows Recovery") for p in parts):
            has_win = True
            results.append({
                "os": "Windows",
                "name": "Windows（已检出分区，待授权扫描 ESP 写入精确引导）",
                "kind": "windows-pending",
                "source": f"{efi_part or disk.get('DeviceIdentifier', '')} (ESP 未挂载)",
                "uefi_path": f"{efi_uefi}/\\EFI\\Microsoft\\Boot\\..." if efi_uefi else "(需挂载 ESP 确认)",
                "needs_custom_entry": True,
                "entry": None,
            })
        if not has_lin and any("Linux" in str(p.get("Content", "")) for p in parts):
            has_lin = True
            results.append({
                "os": "Linux",
                "name": "Linux（已检出分区，待授权扫描 ESP 写入精确引导）",
                "kind": "linux-pending",
                "source": f"{efi_part or disk.get('DeviceIdentifier', '')} (ESP 未挂载)",
                "uefi_path": f"{efi_uefi}/\\EFI\\...\\.efi" if efi_uefi else "(需挂载 ESP 确认)",
                "needs_custom_entry": True,
                "entry": None,
            })

    return {"detected": results}


def merge_entries_into_config(cfg_path: Path, detected: list[dict], preserve_from_cfg: Path | None = None) -> dict:
    """Safely merge preserved user Entries + auto-detected Windows/Linux Entries into config.plist."""
    d = plistlib.loads(cfg_path.read_bytes())
    misc = d.setdefault("Misc", {})

    existing: list[dict] = list(misc.get("Entries", []) or [])
    if preserve_from_cfg and preserve_from_cfg.is_file():
        try:
            old = plistlib.loads(preserve_from_cfg.read_bytes())
            old_entries = old.get("Misc", {}).get("Entries", []) or []
            existing_keys = {str(e.get("Path", "")).lower() for e in existing}
            for e in old_entries:
                pk = str(e.get("Path", "")).lower()
                if pk and pk not in existing_keys:
                    existing.append(e)
                    existing_keys.add(pk)
            # Also preserve BlessOverride unless superseded by explicit Windows Entry
            old_bless = old.get("Misc", {}).get("BlessOverride", []) or []
            if old_bless and not misc.get("BlessOverride"):
                misc["BlessOverride"] = list(old_bless)
        except Exception:
            pass

    existing_keys = {str(e.get("Path", "")).lower() for e in existing}
    added = []
    has_win_entry = any("bootmgfw" in str(e.get("Path", "")).lower() for e in existing)

    for item in detected:
        ent = item.get("entry")
        if not ent:
            continue
        pk = str(ent.get("Path", "")).lower()
        if pk and pk not in existing_keys:
            existing.append(ent)
            existing_keys.add(pk)
            added.append(ent["Name"])
            if item.get("kind") == "windows":
                has_win_entry = True

    misc["Entries"] = existing

    # Prevent duplicate gray 'NO NAME' disk if Windows is already explicitly registered in Misc.Entries
    if has_win_entry and misc.get("BlessOverride"):
        misc["BlessOverride"] = [
            b for b in misc["BlessOverride"] if "bootmgfw-orig.efi" not in str(b).lower()
        ]

    with open(cfg_path, "wb") as f:
        plistlib.dump(d, f, sort_keys=False)

    return {
        "total_entries": len(existing),
        "added": added,
        "entries": [{"name": e.get("Name", ""), "path": e.get("Path", "")} for e in existing],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Detect installed OSes and update OpenCore Misc.Entries safely.")
    parser.add_argument("--scan", action="store_true", help="Scan and print detected operating systems")
    parser.add_argument("--apply-config", type=Path, help="Merge detected OS entries into target config.plist")
    parser.add_argument("--preserve-from", type=Path, help="Optional old config.plist whose Misc.Entries should be preserved")
    parser.add_argument("--mount-esp", action="store_true", help="Temporarily mount unmounted EFI partitions while scanning (may require root)")
    parser.add_argument("--json", action="store_true", help="Output JSON")
    args = parser.parse_args()

    res = scan_all_operating_systems(mount_esp=args.mount_esp)
    detected = res["detected"]

    if args.apply_config:
        merge_info = merge_entries_into_config(args.apply_config, detected, preserve_from_cfg=args.preserve_from)
        res["merged"] = merge_info
        if not args.json:
            print(f"[OK] 多系统引导同步完成：共 {merge_info['total_entries']} 条自定义 OpenCore 启动项（新增：{', '.join(merge_info['added']) or '无新增/已保留现有'}）")
            for e in merge_info["entries"]:
                print(f"  - {e['name']}: {e['path']}")
        else:
            print(json.dumps(res, ensure_ascii=False, indent=2))
        return 0

    if args.json:
        print(json.dumps(res, ensure_ascii=False, indent=2))
    else:
        print(f"检测到 {len(detected)} 个操作系统：")
        for item in detected:
            tag = "[自动写入 OC Entries]" if item["needs_custom_entry"] else "[OC 原生扫描]"
            print(f"  • {item['name']} ({item['source']}) {tag}")
            print(f"    Path: {item['uefi_path']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
