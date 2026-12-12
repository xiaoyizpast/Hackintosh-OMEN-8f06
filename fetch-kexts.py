#!/usr/bin/env python3
"""HP OMEN 16 (8F06) 统一驱动拉取引擎 (v2.0.0)

依据 tools/kexts.json 从各项目官方 GitHub Release / 直链 / 本仓 MIT 目录拉取驱动，
避免仓库直接分发 GPL 或第三方驱动二进制。

用法：
  python3 fetch-kexts.py [--profile full|minimal] [--dest PATH] [--mirror URL_PREFIX] [--dry-run]
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
import tarfile
import tempfile
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MANIFEST_PATH = HERE / "tools" / "kexts.json"
DEFAULT_DEST = HERE / "boards" / "8F06" / "EFI" / "OC" / "Kexts"
API = "https://api.github.com"


def build_headers(accept: str = "application/vnd.github+json") -> dict[str, str]:
    headers = {
        "Accept": accept,
        "User-Agent": "Hackintosh-OMEN-8f06-Fetcher/2.0",
    }
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def apply_mirror(url: str, mirror: str) -> str:
    if not mirror:
        return url
    if url.startswith("https://api.github.com"):
        return url
    m = mirror.rstrip("/") + "/"
    return m + url


def download_file(url: str, out_path: Path, mirror: str = "", accept: str = "application/octet-stream") -> None:
    target = apply_mirror(url, mirror)
    req = urllib.request.Request(target, headers=build_headers(accept))
    with urllib.request.urlopen(req, timeout=120) as resp, open(out_path, "wb") as f:
        shutil.copyfileobj(resp, f)


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers=build_headers())
    with urllib.request.urlopen(req, timeout=45) as resp:
        return json.load(resp)


def pick_release_asset(assets: list[dict]) -> dict | None:
    archives = [a for a in assets if a["name"].endswith((".zip", ".tar.gz", ".tgz"))]
    rel = [a for a in archives if "RELEASE" in a["name"].upper() and "DEBUG" not in a["name"].upper()]
    non_dbg = [a for a in archives if "DEBUG" not in a["name"].upper()]
    return (rel or non_dbg or archives or [None])[0]


def extract_archive(archive_path: Path, out_dir: Path) -> None:
    if zipfile.is_zipfile(archive_path):
        with zipfile.ZipFile(archive_path) as zf:
            zf.extractall(out_dir)
    elif tarfile.is_tarfile(archive_path):
        with tarfile.open(archive_path) as tf:
            tf.extractall(out_dir)
    else:
        raise RuntimeError(f"Unsupported archive format: {archive_path.name}")


def copy_kext_clean(src: Path, dest_dir: Path) -> None:
    dst = dest_dir / src.name
    if dst.exists():
        shutil.rmtree(dst)
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns("._*", ".DS_Store"))


def find_and_copy_kexts(search_root: Path, wanted: list[str], dest_dir: Path) -> list[str]:
    copied = []
    wanted_set = set(wanted)
    # 优先选择路径最短（最顶层）的匹配，避免误复制 PlugIns 里的同名子 kext 或 __MACOSX
    matches: dict[str, Path] = {}
    for root, dirs, _ in os.walk(search_root):
        if "__MACOSX" in root:
            continue
        # 不深入已找到的 .kext 内部继续搜同名
        for d in list(dirs):
            if d in wanted_set:
                cand = Path(root) / d
                if d not in matches or len(cand.parts) < len(matches[d].parts):
                    matches[d] = cand
                dirs.remove(d)
    for name in wanted:
        if name in matches:
            copy_kext_clean(matches[name], dest_dir)
            copied.append(name)
    return copied


def process_source(src: dict, wanted: list[str], dest_dir: Path, mirror: str, dry_run: bool) -> str:
    stype = src["type"]
    label = src["label"]

    if stype == "local":
        lp = HERE / src["local_path"]
        if not lp.is_dir():
            raise RuntimeError(f"Local kext missing: {lp}")
        if not dry_run:
            copy_kext_clean(lp, dest_dir)
        return f"local ({src['local_path']})"

    if stype == "local_or_release":
        lp = HERE / src["local_path"]
        if lp.is_dir():
            if not dry_run:
                copy_kext_clean(lp, dest_dir)
            return f"local ({src['local_path']})"
        stype = "github_release"

    if stype == "github_release":
        repo = src["repo"]
        rel = fetch_json(f"{API}/repos/{repo}/releases/latest")
        asset = pick_release_asset(rel.get("assets", []))
        if not asset:
            raise RuntimeError(f"{repo} has no release archive")
        tag = rel.get("tag_name", "latest")
        dl_url = asset["browser_download_url"]
        if dry_run:
            return f"{tag} -> {asset['name']}"
        with tempfile.TemporaryDirectory() as td:
            tdp = Path(td)
            arc = tdp / asset["name"]
            download_file(dl_url, arc, mirror=mirror)
            ex = tdp / "x"
            ex.mkdir()
            extract_archive(arc, ex)
            got = find_and_copy_kexts(ex, wanted, dest_dir)
            missing = [w for w in wanted if w not in got]
            if missing:
                raise RuntimeError(f"Missing in archive: {', '.join(missing)}")
        return f"{tag} ({asset['name']})"

    if stype == "direct_url":
        url = src["url"]
        fname = url.rsplit("/", 1)[-1]
        if dry_run:
            return f"direct -> {fname}"
        with tempfile.TemporaryDirectory() as td:
            tdp = Path(td)
            arc = tdp / fname
            download_file(url, arc, mirror=mirror)
            ex = tdp / "x"
            ex.mkdir()
            extract_archive(arc, ex)
            got = find_and_copy_kexts(ex, wanted, dest_dir)
            missing = [w for w in wanted if w not in got]
            if missing:
                raise RuntimeError(f"Missing in archive: {', '.join(missing)}")
        return f"direct ({fname})"

    if stype == "github_repo_zip":
        repo = src["repo"]
        ref = src.get("ref", "main")
        url = f"https://github.com/{repo}/archive/refs/heads/{ref}.zip"
        if dry_run:
            return f"{repo}@{ref}"
        with tempfile.TemporaryDirectory() as td:
            tdp = Path(td)
            arc = tdp / "repo.zip"
            download_file(url, arc, mirror=mirror)
            ex = tdp / "x"
            ex.mkdir()
            extract_archive(arc, ex)
            subdir = src.get("subdir", "")
            search_root = ex
            if subdir:
                cands = list(ex.glob(f"*/{subdir}"))
                if cands:
                    search_root = cands[0]
            got = find_and_copy_kexts(search_root, wanted, dest_dir)
            missing = [w for w in wanted if w not in got]
            if missing:
                raise RuntimeError(f"Missing in repo zip: {', '.join(missing)}")
        return f"{repo}@{ref}"

    raise RuntimeError(f"Unknown source type: {stype}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch HP OMEN 8F06 kexts from official upstream releases.")
    parser.add_argument("--profile", choices=["minimal", "full"], default="full", help="Driver profile (default: full)")
    parser.add_argument("--dest", type=Path, default=DEFAULT_DEST, help="Destination Kexts directory")
    parser.add_argument("--mirror", default=os.environ.get("GH_MIRROR", ""), help="Optional GitHub download mirror prefix (e.g. https://gh-proxy.com/)")
    parser.add_argument("--dry-run", action="store_true", help="Only verify release metadata without downloading")
    args = parser.parse_args()

    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    profile_kexts = set(manifest["profiles"][args.profile])

    if not args.dry_run:
        args.dest.mkdir(parents=True, exist_ok=True)

    print(f"==> Profile : {args.profile} ({len(profile_kexts)} kexts)")
    print(f"==> Dest    : {args.dest}")
    if args.mirror:
        print(f"==> Mirror  : {args.mirror}")
    print()

    ok, fail = [], []
    for src in manifest["sources"]:
        wanted = [k for k in src["kexts"] if k in profile_kexts]
        if not wanted:
            continue
        label = src["label"]
        try:
            info = process_source(src, wanted, args.dest, args.mirror, args.dry_run)
            print(f"  [OK] {label}: {info} -> {', '.join(wanted)}")
            ok.append((label, info))
        except Exception as exc:
            print(f"  [FAIL] {label}: {exc}")
            fail.append((label, str(exc)))

    print()
    print(f"完成: {len(ok)} 成功, {len(fail)} 失败")
    if fail:
        print("提示：如遇到 GitHub API 速率限制，可设置环境变量 GITHUB_TOKEN 或传入 --mirror https://gh-proxy.com/ 重试。")
        return 1
    print("说明：GPL-2.0 / GPL-3.0 驱动（VoodooI2C / BlueToolFixup / VoodooPS2 / RealtekRTL8111）均直接从官方仓库实时拉取，本仓库不直接分发二进制。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
