#!/usr/bin/env python3
"""HP OMEN 16 (8F06) 统一驱动拉取引擎 (v2.1.1 — 零 GitHub API 限流版)

彻底消除匿名访问 api.github.com 触发 403 rate limit exceeded 的问题：
  1. 优先通过 github.com/<repo>/releases/latest 重定向 + expanded_assets HTML 解析最新 Release（0 API 配额消耗）
  2. 若显式配置了 GITHUB_TOKEN 且网页解析失败，再尝试 api.github.com
  3. 若仍受网络环境影响，自动兜底使用 tools/kexts.json 中预验证过的官方 Release 直链 fallback_url（同样支持 --mirror 国内加速）

用法：
  python3 fetch-kexts.py [--profile full|minimal] [--dest PATH] [--mirror URL_PREFIX] [--dry-run]
"""
from __future__ import annotations

import argparse
import json
import os
import re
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


def build_headers(accept: str = "*/*", use_auth: bool = False) -> dict[str, str]:
    headers = {
        "Accept": accept,
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Hackintosh-OMEN-8f06/2.1",
    }
    if use_auth:
        token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
        if token:
            headers["Authorization"] = f"Bearer {token}"
    return headers


def apply_mirror(url: str, mirror: str) -> str:
    if not mirror:
        return url
    if url.startswith("https://api.github.com"):
        return url
    return mirror.rstrip("/") + "/" + url


def download_file(url: str, out_path: Path, mirror: str = "") -> None:
    candidates = [apply_mirror(url, mirror)]
    if mirror:
        candidates.append(url)
    last_err: Exception | None = None
    for target in candidates:
        try:
            req = urllib.request.Request(target, headers=build_headers("application/octet-stream"))
            with urllib.request.urlopen(req, timeout=120) as resp, open(out_path, "wb") as f:
                shutil.copyfileobj(resp, f)
            if out_path.stat().st_size > 256:
                return
        except Exception as exc:
            last_err = exc
    raise RuntimeError(f"Download failed: {last_err}")


def pick_asset_name(names_and_urls: list[tuple[str, str]]) -> tuple[str, str] | None:
    archives = [(n, u) for n, u in names_and_urls if n.endswith((".zip", ".tar.gz", ".tgz"))]
    rel = [(n, u) for n, u in archives if "RELEASE" in n.upper() and "DEBUG" not in n.upper()]
    non_dbg = [(n, u) for n, u in archives if "DEBUG" not in n.upper()]
    return (rel or non_dbg or archives or [None])[0]


def resolve_release_via_web(repo: str, mirror: str = "") -> tuple[str, str, str] | None:
    """Zero-API-quota resolution via github.com/<repo>/releases/latest -> expanded_assets/<tag>."""
    try:
        latest_url = f"https://github.com/{repo}/releases/latest"
        req = urllib.request.Request(latest_url, headers=build_headers("text/html"))
        with urllib.request.urlopen(req, timeout=20) as resp:
            final_url = resp.geturl()
        m = re.search(r"/releases/tag/([^/?#]+)", final_url)
        if not m:
            return None
        tag = m.group(1)
        exp_url = f"https://github.com/{repo}/releases/expanded_assets/{tag}"
        req2 = urllib.request.Request(exp_url, headers=build_headers("text/html"))
        with urllib.request.urlopen(req2, timeout=20) as resp2:
            html = resp2.read().decode("utf-8", errors="ignore")
        hrefs = re.findall(r'href="(/' + re.escape(repo) + r'/releases/download/[^"]+)"', html)
        pairs = []
        seen = set()
        for h in hrefs:
            if h in seen:
                continue
            seen.add(h)
            name = h.rsplit("/", 1)[-1]
            pairs.append((name, "https://github.com" + h))
        picked = pick_asset_name(pairs)
        if not picked:
            return None
        return (tag, picked[0], picked[1])
    except Exception:
        return None


def resolve_release_via_api(repo: str) -> tuple[str, str, str] | None:
    """Fallback to GitHub REST API (primarily when GITHUB_TOKEN is available)."""
    try:
        req = urllib.request.Request(
            f"{API}/repos/{repo}/releases/latest",
            headers=build_headers("application/vnd.github+json", use_auth=True),
        )
        with urllib.request.urlopen(req, timeout=25) as resp:
            rel = json.load(resp)
        pairs = [(a["name"], a["browser_download_url"]) for a in rel.get("assets", [])]
        picked = pick_asset_name(pairs)
        if not picked:
            return None
        return (rel.get("tag_name", "latest"), picked[0], picked[1])
    except Exception:
        return None


def resolve_github_release(src: dict, mirror: str = "") -> tuple[str, str, str]:
    repo = src["repo"]
    # 1. Zero-API web resolution (never hits 60/hr rate limit!)
    res = resolve_release_via_web(repo, mirror=mirror)
    if res:
        return res
    # 2. Authenticated or opportunistic API resolution
    if os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN"):
        res = resolve_release_via_api(repo)
        if res:
            return res
    # 3. Verified pinned fallback URL (zero API, works through any mirror!)
    fb = src.get("fallback_url", "")
    if fb:
        fname = fb.rsplit("/", 1)[-1]
        return ("pinned", fname, fb)
    # 4. Last-resort anonymous API
    res = resolve_release_via_api(repo)
    if res:
        return res
    raise RuntimeError(f"Could not resolve release for {repo}")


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
    matches: dict[str, Path] = {}
    for root, dirs, _ in os.walk(search_root):
        if "__MACOSX" in root:
            continue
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
        tag, fname, dl_url = resolve_github_release(src, mirror=mirror)
        if dry_run:
            return f"{tag} -> {fname}"
        with tempfile.TemporaryDirectory() as td:
            tdp = Path(td)
            arc = tdp / fname
            download_file(dl_url, arc, mirror=mirror)
            ex = tdp / "x"
            ex.mkdir()
            extract_archive(arc, ex)
            got = find_and_copy_kexts(ex, wanted, dest_dir)
            missing = [w for w in wanted if w not in got]
            if missing:
                raise RuntimeError(f"Missing in archive: {', '.join(missing)}")
        return f"{tag} ({fname})"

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
    parser = argparse.ArgumentParser(description="Fetch HP OMEN 8F06 kexts without GitHub API rate limits.")
    parser.add_argument("--profile", choices=["minimal", "full"], default="full", help="Driver profile (default: full)")
    parser.add_argument("--dest", type=Path, default=DEFAULT_DEST, help="Destination Kexts directory")
    parser.add_argument("--mirror", default=os.environ.get("GH_MIRROR", ""), help="Optional GitHub download mirror prefix (e.g. https://gh-proxy.com/)")
    parser.add_argument("--dry-run", action="store_true", help="Only verify release resolution without downloading")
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
        print("提示：如遇到网络超时，可传入 --mirror https://gh-proxy.com/ 重试。")
        return 1
    print("说明：GPL-2.0 / GPL-3.0 驱动（VoodooI2C / BlueToolFixup / VoodooPS2 / RealtekRTL8111）均直接从官方仓库实时拉取，本仓库不直接分发二进制。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
