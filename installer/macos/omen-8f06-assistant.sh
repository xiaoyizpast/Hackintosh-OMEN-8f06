#!/bin/bash
# HP OMEN 16 (主板 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070)
# macOS 安全防踩坑部署与多系统 OpenCore 引擎 (v2.2.0)
# 联合维护：@xiaoyizpast & @Game-5040 (MIT License)
#
# v2.2.0 核心安全保证：
#   1. 升级本机 ESP 时 100% 保留原有 Misc -> Entries / BlessOverride / 真实 SMBIOS
#   2. 自动扫描全盘所有物理磁盘的 Windows / Ubuntu / Linux 系统并派生精确 UEFI DevicePath 写入 OpenCore
#   3. 自动保留已安装的 AWDL 版 WTLWireless.kext（含 WTLWirelessAwdlIf）与用户自定义 UTBMap.kext
#   4. 零 GitHub API 403 限流（网页解析 + 预验证 fallback_url）
#   5. continuity-camera-caps 与 Dock 偏好严格作用于实际登录用户 ($SUDO_USER)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
EFI_TEMPLATE="$REPO_ROOT/boards/8F06/EFI"
OS_DETECTOR="$HERE/detect-os-entries.py"
USER_HOME="$HOME"
[ -n "${SUDO_USER:-}" ] && USER_HOME="$(dscl . -read /Users/"$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}' || echo "$HOME")"
DESKTOP="$USER_HOME/Desktop"

ensure_sudo() {
  if [ "$(id -u)" -ne 0 ]; then
    echo "==> 需要系统管理员密码..."
    sudo -v
  fi
}

run_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

run_as_user() {
  if [ -n "${SUDO_USER:-}" ] && [ "$(id -u)" -eq 0 ]; then
    sudo -u "$SUDO_USER" -H "$@"
  else
    "$@"
  fi
}

pick_best_mirror() {
  if [ -n "${GH_MIRROR:-}" ]; then
    echo "$GH_MIRROR"
    return
  fi
  if curl -fsI --connect-timeout 3 --max-time 5 "https://github.com/acidanthera/Lilu/releases" >/dev/null 2>&1; then
    echo ""
  elif curl -fsI --connect-timeout 3 --max-time 5 "https://gh-proxy.com/https://github.com" >/dev/null 2>&1; then
    echo "https://gh-proxy.com/"
  else
    echo ""
  fi
}

fetch_kexts_smart() {
  local dest="$1"
  local profile="${2:-full}"
  local mirror
  mirror="$(pick_best_mirror)"
  local tried=()
  for m in "$mirror" "https://gh-proxy.com/" ""; do
    local dup=0
    for t in "${tried[@]:-}"; do [ "$t" = "$m" ] && dup=1; done
    [ "$dup" -eq 1 ] && continue
    tried+=("$m")
    if [ -n "$m" ]; then
      echo "==> 通过镜像线路拉取驱动 ($m)..."
      if python3 "$REPO_ROOT/fetch-kexts.py" --profile "$profile" --dest "$dest" --mirror "$m"; then
        return 0
      fi
    else
      echo "==> 通过 GitHub 零 API 线路拉取驱动..."
      if python3 "$REPO_ROOT/fetch-kexts.py" --profile "$profile" --dest "$dest"; then
        return 0
      fi
    fi
    echo "  [WARN] 当前线路拉取失败，切换下一线路重试..."
  done
  return 1
}

mount_internal_esp() {
  local esp_dev esp_mnt
  esp_dev="$(diskutil list internal physical | awk '/EFI/ {print $NF; exit}')"
  [ -n "$esp_dev" ] || { echo "[ERR] 未找到内置磁盘 ESP 分区" >&2; return 1; }
  esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
  if [ -z "$esp_mnt" ]; then
    run_root diskutil mount "$esp_dev" >/dev/null
    esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
  fi
  [ -n "$esp_mnt" ] && [ -d "$esp_mnt" ] || { echo "[ERR] 无法挂载 $esp_dev" >&2; return 1; }
  echo "$esp_dev|$esp_mnt"
}

# ==============================================================================
# 1. 仅扫描全盘多操作系统并将 Windows/Linux 启动项安全写入 OpenCore（不动其他驱动）
# ==============================================================================
sync_os_entries_only() {
  ensure_sudo
  local pair esp_dev esp_mnt
  pair="$(mount_internal_esp)"
  esp_dev="${pair%%|*}"
  esp_mnt="${pair#*|}"
  local cfg="$esp_mnt/EFI/OC/config.plist"
  [ -f "$cfg" ] || { echo "[ERR] 未找到 $cfg"; return 1; }

  local bk="$DESKTOP/config-before-os-sync-$(date +%Y%m%d-%H%M%S).plist"
  cp "$cfg" "$bk"
  [ -n "${SUDO_USER:-}" ] && run_root chown "$SUDO_USER" "$bk" 2>/dev/null || true
  echo "  [OK] 已备份当前 config.plist 到桌面: $bk"

  # 若存在 HP 8F06 bootmgfw-orig.efi 占位，确保 .contentVisibility=Disabled 防套娃
  if [ -f "$esp_mnt/EFI/Microsoft/Boot/bootmgfw-orig.efi" ] && [ ! -f "$esp_mnt/EFI/Microsoft/Boot/.contentVisibility" ]; then
    printf 'Disabled' > "$esp_mnt/EFI/Microsoft/Boot/.contentVisibility"
    echo "  [OK] 已写入 EFI/Microsoft/Boot/.contentVisibility = Disabled（防选单套娃）"
  fi

  python3 "$OS_DETECTOR" --apply-config "$cfg" --mount-esp
  plutil -lint "$cfg"
  sync
  echo "  [OK] 多系统 OpenCore 引导项已校验并保存！"
}

# ==============================================================================
# 2. 安全构建 / 升级 EFI（100% 保护原有 Misc.Entries / SMBIOS / AWDL / UTBMap + 自动多系统扫描）
# ==============================================================================
deploy_efi_core() {
  local target_mode="$1"  # esp | desktop
  local profile="${2:-full}"

  local work
  work="$(mktemp -d /tmp/omen8f06-efi.XXXXXX)"
  local stage="$work/EFI"

  echo
  echo "==> [EFI 1/5] 复制 OpenCore 1.0.9 (8F06) 基础模板..."
  COPYFILE_DISABLE=1 cp -RX "$EFI_TEMPLATE" "$stage"
  rm -f "$stage/OC/Kexts/README.md"

  echo "==> [EFI 2/5] 拉取 macOS 26.7.3 驱动与 NullMothSafe.efi 急救工具（零 API 限流）..."
  fetch_kexts_smart "$stage/OC/Kexts" "$profile" || { rm -rf "$work"; return 1; }

  mkdir -p "$stage/OC/Tools"
  local safe_url="https://raw.githubusercontent.com/nullmoth/1401/3742afa/mac/Resources/NullMothSafe.efi"
  local safe_sha="54f03812a91bed6ec7ad755554c520316443c8e08f755d25420f289cb2e9d734"
  local has_safe=0
  for prefix in "$(pick_best_mirror)" "https://gh-proxy.com/" ""; do
    local u="${prefix:+${prefix%/}/}$safe_url"
    if curl -fsSL --connect-timeout 8 --max-time 30 "$u" -o "$stage/OC/Tools/NullMothSafe.efi" 2>/dev/null; then
      if [ "$(shasum -a 256 "$stage/OC/Tools/NullMothSafe.efi" | awk '{print $1}')" = "$safe_sha" ]; then
        has_safe=1
        echo "  [OK] NullMothSafe.efi SHA-256 校验通过"
        break
      fi
    fi
  done
  [ "$has_safe" -eq 1 ] || rm -f "$stage/OC/Tools/NullMothSafe.efi"

  local esp_dev="" esp_mnt="" old_cfg="" preserved_utbmap=0
  if [ "$target_mode" = "esp" ]; then
    ensure_sudo
    local pair
    pair="$(mount_internal_esp)"
    esp_dev="${pair%%|*}"
    esp_mnt="${pair#*|}"
    [ -f "$esp_mnt/EFI/OC/config.plist" ] && old_cfg="$esp_mnt/EFI/OC/config.plist"

    # 保护 1：若现有 ESP 的 WTLWireless.kext 已是 AWDL 构建，自动保留它！
    local old_wtl_native="$esp_mnt/EFI/OC/Kexts/WTLWireless.kext/Contents/PlugIns/WTLWirelessNative.kext/Contents/MacOS/WTLWirelessNative"
    if [ -f "$old_wtl_native" ] && strings "$old_wtl_native" 2>/dev/null | grep -q "WTLWirelessAwdlIf"; then
      echo "  [OK] 检测到本机已安装 AWDL 版 WTLWireless.kext，自动原样保留（不降级为无 AWDL 标准版）"
      rm -rf "$stage/OC/Kexts/WTLWireless.kext"
      COPYFILE_DISABLE=1 cp -RX "$esp_mnt/EFI/OC/Kexts/WTLWireless.kext" "$stage/OC/Kexts/WTLWireless.kext"
    fi

    # 保护 2：若现有 ESP 存在用户自定义 UTBMap.kext，自动保留！
    if [ -d "$esp_mnt/EFI/OC/Kexts/UTBMap.kext" ]; then
      echo "  [OK] 检测到用户自定义 USB 映射 UTBMap.kext，自动原样保留"
      COPYFILE_DISABLE=1 cp -RX "$esp_mnt/EFI/OC/Kexts/UTBMap.kext" "$stage/OC/Kexts/UTBMap.kext"
      preserved_utbmap=1
    fi
  fi

  echo "==> [EFI 3/5] 继承原 SMBIOS / 自定义项，并扫描全盘多操作系统写入 OpenCore..."
  python3 - "$stage/OC/config.plist" "$old_cfg" "$has_safe" "$preserved_utbmap" <<'PY'
import os, plistlib, secrets, sys, uuid
stage_cfg, old_cfg, has_safe, has_utbmap = sys.argv[1], sys.argv[2], sys.argv[3] == "1", sys.argv[4] == "1"
d = plistlib.load(open(stage_cfg, "rb"))
gen = d["PlatformInfo"]["Generic"]

inherited_smbios = False
if old_cfg and os.path.isfile(old_cfg):
    try:
        old = plistlib.load(open(old_cfg, "rb"))
        og = old.get("PlatformInfo", {}).get("Generic", {})
        sn = og.get("SystemSerialNumber", "")
        if sn and sn != "C02XXXXXXXXXX" and not sn.startswith("0000"):
            for k in ("SystemSerialNumber", "MLB", "SystemUUID", "ROM"):
                if k in og: gen[k] = og[k]
            inherited_smbios = True
            print("  [OK] 已完整继承本机原有真实 SMBIOS（Apple ID / iMessage 不断连）")
    except Exception as e:
        print("  [WARN] 读取旧 config.plist 失败:", e)

if not inherited_smbios:
    abc = "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789"
    gen["SystemSerialNumber"] = "C02" + "".join(secrets.choice(abc) for _ in range(5)) + "ML7H"
    gen["MLB"] = "C02" + "".join(secrets.choice(abc) for _ in range(10)) + "0001"
    gen["SystemUUID"] = str(uuid.uuid4()).upper()
    rom = bytearray(secrets.token_bytes(6))
    rom[0] = (rom[0] & 0xFE) | 0x02
    gen["ROM"] = bytes(rom)
    print(f"  [OK] 已自动生成本机独立 SMBIOS: {gen['SystemSerialNumber']}")

if has_utbmap:
    for item in d["Kernel"]["Add"]:
        if item.get("BundlePath") == "UTBDefault.kext":
            item["Enabled"] = False
    if not any(item.get("BundlePath") == "UTBMap.kext" for item in d["Kernel"]["Add"]):
        idx = next((i + 1 for i, it in enumerate(d["Kernel"]["Add"]) if it.get("BundlePath") == "USBToolBox.kext"), len(d["Kernel"]["Add"]))
        d["Kernel"]["Add"].insert(idx, {
            "Arch": "Any", "BundlePath": "UTBMap.kext", "Comment": "Preserved custom USB map",
            "Enabled": True, "ExecutablePath": "", "MaxKernel": "", "MinKernel": "", "PlistPath": "Contents/Info.plist",
        })

if has_safe:
    tools = d.setdefault("Misc", {}).setdefault("Tools", [])
    if not any(t.get("Path") == "NullMothSafe.efi" for t in tools):
        tools.append({
            "Arguments": "", "Auxiliary": True,
            "Comment": "NullMoth 1401 emergency recovery tool (boot without NVIDIA driver)",
            "Enabled": True, "Flavour": "Auto", "FullNvramAccess": False,
            "Name": "1401: NullMothSafe Recovery", "Path": "NullMothSafe.efi",
            "RealPath": False, "TextMode": False,
        })

plistlib.dump(d, open(stage_cfg, "wb"), sort_keys=False)
PY

  # 关键核心修复：继承原有 Misc -> Entries / BlessOverride + 全盘扫描 Windows / Linux 自动写入 OpenCore！
  echo "==> [EFI 4/5] 检测全盘操作系统（Windows / Ubuntu / Linux）并合并进 OpenCore 选单..."
  local det_args=(--apply-config "$stage/OC/config.plist")
  [ -n "$old_cfg" ] && det_args+=(--preserve-from "$old_cfg")
  [ "$target_mode" = "esp" ] && det_args+=(--mount-esp)
  python3 "$OS_DETECTOR" "${det_args[@]}"

  plutil -lint "$stage/OC/config.plist"

  echo "==> [EFI 5/5] 写入目标 ($target_mode)..."
  if [ "$target_mode" = "desktop" ]; then
    local out_dir="$DESKTOP/OMEN-8F06-EFI/EFI"
    mkdir -p "$(dirname "$out_dir")"
    rm -rf "$out_dir"
    COPYFILE_DISABLE=1 cp -RX "$stage" "$out_dir"
    find "$out_dir" -name '._*' -delete 2>/dev/null || true
    if [ -d "$REPO_ROOT/installer/recovery-kit" ]; then
      rm -rf "$DESKTOP/OMEN-8F06-EFI/RecoveryKit"
      COPYFILE_DISABLE=1 cp -RX "$REPO_ROOT/installer/recovery-kit" "$DESKTOP/OMEN-8F06-EFI/RecoveryKit"
      echo "  [OK] 已附带 RecoveryKit（联网 / 黑屏急救包）至桌面"
    fi
    echo "  [OK] 完整 EFI 已导出至桌面: $out_dir"
  else
    local bk="$DESKTOP/EFI-backup-$(date +%Y%m%d-%H%M%S).zip"
    if [ -d "$esp_mnt/EFI" ]; then
      (cd "$esp_mnt" && zip -qr "$bk" EFI)
      [ -n "${SUDO_USER:-}" ] && run_root chown "$SUDO_USER" "$bk" 2>/dev/null || true
      echo "  [OK] 已整盘备份原 ESP 到桌面: $bk"
    fi
    run_root mkdir -p "$esp_mnt/EFI"
    run_root rm -rf "$esp_mnt/EFI/OC" "$esp_mnt/EFI/BOOT"
    COPYFILE_DISABLE=1 run_root cp -RX "$stage/OC"   "$esp_mnt/EFI/OC"
    COPYFILE_DISABLE=1 run_root cp -RX "$stage/Boot" "$esp_mnt/EFI/BOOT"
    run_root find "$esp_mnt/EFI/OC" "$esp_mnt/EFI/BOOT" -name '._*' -delete 2>/dev/null || true
    plutil -lint "$esp_mnt/EFI/OC/config.plist"
    run_root nvram bluetoothExternalDongleFailed=%00 2>/dev/null || true
    run_root nvram bluetoothInternalControllerInfo=%00%00%00%00%00%00%00%00%00%00%00%00%00%00 2>/dev/null || true
    sync
    echo "  [OK] 本机 ESP 已安全更新（Windows / Linux 启动项、AWDL、SMBIOS 全部完好保留）！"
  fi

  rm -rf "$work"
}

# ==============================================================================
# 3. 常见雷区一键排障修复
# ==============================================================================
fix_common_issues() {
  ensure_sudo
  echo
  echo "==> 正在执行一键排障修复..."
  run_root nvram bluetoothExternalDongleFailed=%00 2>/dev/null || true
  run_root nvram bluetoothInternalControllerInfo=%00%00%00%00%00%00%00%00%00%00%00%00%00%00 2>/dev/null || true
  echo "  [OK] 已写入 BlueToolFixup 所需蓝牙 NVRAM 键值"

  local nvconf="/Library/GPUBundles/nvmtl/nvrm610.conf"
  if [ -f "$nvconf" ] && grep -qE "NVMTL_TILE_SHADING=1|NVMTL_GPU_ICB=1|NVK_HWRT_QUERY=1|NVMTL_GAME_GPU_PRIORITY=1|NVMTL_ASYNC_.*=0" "$nvconf"; then
    local bk="/tmp/nvrm610.conf.bak.$(date +%Y%m%d-%H%M%S)"
    run_root cp "$nvconf" "$bk"
    run_root sed -i '' -E '/^(NVMTL_TILE_SHADING|NVMTL_GPU_ICB|NVK_HWRT_QUERY|NVMTL_GAME_GPU_PRIORITY|NVMTL_ASYNC_)/d' "$nvconf"
    echo "  [OK] 已清理 $nvconf 中导致掉帧与 Electron 闪烁的实验参数（备份：$bk）"
  else
    echo "  [OK] $nvconf 干净无高危参数"
  fi

  run_as_user defaults write com.apple.dock magnification -bool false 2>/dev/null || true
  run_as_user killall Dock 2>/dev/null || true
  echo "  [OK] 已关闭登录用户 Dock 放大动画（消除高刷 HiDPI 掉帧）"

  run_root killall coreaudiod 2>/dev/null || true
  echo "  [OK] 已刷新系统音频守护 coreaudiod"
}

# ==============================================================================
# CLI 入口（供 Macos setup tool.app 与终端调用）
# ==============================================================================
case "${1:-}" in
  --scan-os)
    shift
    python3 "$OS_DETECTOR" --scan "$@"
    ;;
  --sync-os-entries)
    sync_os_entries_only
    ;;
  --efi-desktop)
    deploy_efi_core "desktop" "full"
    ;;
  --efi-esp)
    deploy_efi_core "esp" "full"
    ;;
  --fix-common)
    fix_common_issues
    ;;
  --rollback-file)
    zip_path="${2:?missing backup zip path}"
    [ -f "$zip_path" ] || { echo "[ERR] 找不到备份包: $zip_path"; exit 1; }
    ensure_sudo
    pair="$(mount_internal_esp)"
    esp_mnt="${pair#*|}"
    tmp="$(mktemp -d /tmp/omen8f06-restore.XXXXXX)"
    unzip -q "$zip_path" -d "$tmp"
    [ -d "$tmp/EFI/OC" ] || { rm -rf "$tmp"; echo "[ERR] 备份包缺少 EFI/OC"; exit 1; }
    run_root rm -rf "$esp_mnt/EFI/OC" "$esp_mnt/EFI/BOOT"
    COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/OC" "$esp_mnt/EFI/OC"
    [ -d "$tmp/EFI/BOOT" ] && COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/BOOT" "$esp_mnt/EFI/BOOT"
    [ -d "$tmp/EFI/Boot" ] && COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/Boot" "$esp_mnt/EFI/BOOT"
    run_root find "$esp_mnt/EFI/OC" -name '._*' -delete 2>/dev/null || true
    rm -rf "$tmp"
    sync
    echo "  [OK] 已成功从 $(basename "$zip_path") 还原本机 ESP！"
    ;;
  --run-batch)
    shift
    ensure_sudo
    for task in "$@"; do
      case "$task" in
        efi-esp)     deploy_efi_core "esp" "full" ;;
        sync-os)     sync_os_entries_only ;;
        efi-desktop) deploy_efi_core "desktop" "full" ;;
        mic)         run_root bash "$REPO_ROOT/mic/install.sh" ;;
        zfan)        run_root bash "$REPO_ROOT/zfan/setup.sh" ;;
        hidpi)       run_root bash "$REPO_ROOT/tools/display-hidpi/install.sh" ;;
        brightness)  run_root bash "$REPO_ROOT/tools/brightness/install.sh" ;;
        cam-caps)    run_as_user bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh" ;;
        audio-eq)    run_root bash "$REPO_ROOT/audio/install.sh" ;;
        fix-common)  fix_common_issues ;;
        verbose)     run_root bash "$REPO_ROOT/tools/boot-verbose/boot-verbose.sh" ;;
      esac
    done
    ;;
  *)
    echo "用法: $0 [--scan-os | --sync-os-entries | --efi-desktop | --efi-esp | --fix-common | --rollback-file <zip> | --run-batch <tasks...>]"
    exit 1
    ;;
esac
