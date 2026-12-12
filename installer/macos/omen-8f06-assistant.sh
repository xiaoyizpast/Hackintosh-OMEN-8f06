#!/bin/bash
# HP OMEN 16 (主板 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070)
# macOS 一键懒人部署与全系统完善向导核心引擎 (v2.0.0)
# 联合维护：@xiaoyizpast & @Game-5040 (MIT License)
#
# 小白用户请直接双击同目录下的「一键部署与系统完善（双击运行）.command」
# 高级命令行用法：
#   bash installer/macos/omen-8f06-assistant.sh           # 启动图形化向导（默认）
#   bash installer/macos/omen-8f06-assistant.sh --check   # 仅运行体检（无需 root）
#   bash installer/macos/omen-8f06-assistant.sh --auto    # 非交互一键满血完善
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
EFI_TEMPLATE="$REPO_ROOT/boards/8F06/EFI"
USER_HOME="$HOME"
[ -n "${SUDO_USER:-}" ] && USER_HOME="$(dscl . -read /Users/"$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}' || echo "$HOME")"
DESKTOP="$USER_HOME/Desktop"

TITLE="HP OMEN 16 (8F06) · macOS 懒人完善向导 v2.0.0"

# ==============================================================================
# 工具函数（原生 macOS 弹窗 + 自动提权 + 镜像容错）
# ==============================================================================
gui_alert() {
  local msg="$1"
  osascript - "$TITLE" "$msg" <<'APPLESCRIPT' >/dev/null 2>&1 || true
on run argv
  display dialog (item 2 of argv) with title (item 1 of argv) buttons {"好"} default button "好"
end run
APPLESCRIPT
}

gui_confirm() {
  local msg="$1"
  local res
  res="$(osascript - "$TITLE" "$msg" <<'APPLESCRIPT' 2>/dev/null || echo "取消"
on run argv
  try
    set r to button returned of (display dialog (item 2 of argv) with title (item 1 of argv) buttons {"取消", "继续"} default button "继续")
    return r
  on error
    return "取消"
  end try
end run
APPLESCRIPT
)"
  [ "$res" = "继续" ]
}

ensure_sudo() {
  if [ "$(id -u)" -ne 0 ]; then
    echo
    echo "==> 此操作需要系统管理员密码，请输入当前登录密码（输入时不会显示星号）："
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

pick_best_mirror() {
  if [ -n "${GH_MIRROR:-}" ]; then
    echo "$GH_MIRROR"
    return
  fi
  # 快速探测 GitHub 直连是否顺畅，不通或慢则自动切国内加速镜像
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
    # 去重
    local dup=0
    for t in "${tried[@]:-}"; do [ "$t" = "$m" ] && dup=1; done
    [ "$dup" -eq 1 ] && continue
    tried+=("$m")
    if [ -n "$m" ]; then
      echo "==> 尝试通过加速线路拉取驱动 ($m)..."
      if python3 "$REPO_ROOT/fetch-kexts.py" --profile "$profile" --dest "$dest" --mirror "$m"; then
        return 0
      fi
    else
      echo "==> 尝试通过 GitHub 直连拉取驱动..."
      if python3 "$REPO_ROOT/fetch-kexts.py" --profile "$profile" --dest "$dest"; then
        return 0
      fi
    fi
    echo "  [WARN] 当前线路拉取失败，自动切换下一线路重试..."
  done
  return 1
}

# ==============================================================================
# 1. 全系统健康体检
# ==============================================================================
run_health_check() {
  local summary=""
  local warns=0
  local ver build cpu model
  ver="$(sw_vers -productVersion 2>/dev/null || echo '?')"
  build="$(sw_vers -buildVersion 2>/dev/null || echo '?')"
  cpu="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo '?')"
  model="$(sysctl -n hw.model 2>/dev/null || echo '?')"

  echo
  echo "=================================================================="
  echo " 🩺 HP OMEN 16 (8F06) · 全系统健康体检报告"
  echo "=================================================================="
  echo " 系统版本 : macOS $ver ($build)"
  echo " 机型标识 : $model"
  echo " 处理器   : $cpu"
  echo

  local loaded
  loaded="$(kmutil showloaded --list-only 2>/dev/null || true)"

  check_item() {
    local name="$1" ok="$2" detail="$3"
    if [ "$ok" -eq 1 ]; then
      printf "  ✅ %-24s %s\n" "$name" "$detail"
      summary+=$'✅ '"$name"$'：'"$detail"$'\n'
    else
      printf "  ⚠️ %-24s %s\n" "$name" "$detail"
      summary+=$'⚠️ '"$name"$'：'"$detail"$'\n'
      warns=$((warns + 1))
    fi
  }

  echo "$loaded" | grep -qi "NVRM" && check_item "NullMoth 显卡驱动" 1 "已加载" || check_item "NullMoth 显卡驱动" 0 "未检测到（请通过 1401 安装 3.4.1）"
  echo "$loaded" | grep -qi "WTLWireless" && check_item "MT7925 Wi-Fi 驱动" 1 "已加载" || check_item "MT7925 Wi-Fi 驱动" 0 "未加载（建议升级最新 EFI）"
  if echo "$loaded" | grep -qi "LegionBtFix" && echo "$loaded" | grep -qi "BtLeDlFix" && echo "$loaded" | grep -qi "BtRpaFix"; then
    check_item "连续互通蓝牙补丁栈" 1 "LegionBtFix + BtLeDlFix + BtRpaFix 齐全"
  else
    check_item "连续互通蓝牙补丁栈" 0 "未齐全（升级最新 EFI 可一键补全）"
  fi
  if ifconfig awdl0 >/dev/null 2>&1; then
    check_item "AirDrop (awdl0)" 1 "接口已启用"
  else
    check_item "AirDrop (awdl0)" 0 "未启用（需含 AWDL 的 WTLWireless 构建）"
  fi
  if echo "$loaded" | grep -qi "ACPCapture" && [ -d /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver ]; then
    check_item "内置双麦与 Siri" 1 "内核与 HAL 插件均就位"
  else
    check_item "内置双麦与 Siri" 0 "未安装完整"
  fi
  echo "$loaded" | grep -qi "S5UsbKill" && check_item "插 USB 关机断电修复" 1 "S5UsbKill 已加载" || check_item "插 USB 关机断电修复" 0 "未加载（升级最新 EFI 可启用）"
  echo "$loaded" | grep -qi "GPUTemp" && check_item "GPU 温度 SMC (TG0D)" 1 "GPUTemp 已加载" || check_item "GPU 温度 SMC (TG0D)" 0 "未加载（升级最新 EFI 可启用）"
  if echo "$loaded" | grep -qi "ECFanPMIO" && [ -d /Applications/Zfan.app ]; then
    local zv
    zv="$(defaults read /Applications/Zfan.app/Contents/Info CFBundleShortVersionString 2>/dev/null || echo '?')"
    check_item "Zfan 散热与功耗控制" 1 "已安装 v$zv + ECFanPMIO"
  else
    check_item "Zfan 散热与功耗控制" 0 "未安装或未加载内核驱动"
  fi
  if ls /Library/Displays/Contents/Resources/Overrides/DisplayVendorID-*/DisplayProductID-* >/dev/null 2>&1; then
    check_item "内屏 240Hz HiDPI 缩放" 1 "已安装 Apple Retina Override"
  else
    check_item "内屏 240Hz HiDPI 缩放" 0 "未安装（仅默认 1280×800）"
  fi
  [ -f /Library/LaunchDaemons/com.local.brightness-early.plist ] \
    && check_item "硬件背光重启记忆" 1 "已启用" \
    || check_item "硬件背光重启记忆" 0 "未安装"
  [ -f /Library/LaunchDaemons/com.dsh.camera-caps.plist ] \
    && check_item "连续互通相机特效垫片" 1 "已启用" \
    || check_item "连续互通相机特效垫片" 0 "未安装"

  # 雷区检测（闪烁与掉帧）
  local nvconf="/Library/GPUBundles/nvmtl/nvrm610.conf"
  if [ -f "$nvconf" ] && grep -qE "NVMTL_TILE_SHADING=1|NVMTL_ASYNC_.*=0" "$nvconf"; then
    check_item "图形配置防闪烁检查" 0 "nvrm610.conf 含高危实验/同步参数！"
  else
    check_item "图形配置防闪烁检查" 1 "nvrm610.conf 干净无雷区"
  fi
  if nvram boot-args 2>/dev/null | grep -q "nvfbvrr=1"; then
    check_item "内屏固定 240Hz 检查" 0 "当前 boot-args 含 nvfbvrr=1（易引起 Electron 闪烁）"
  else
    check_item "内屏固定 240Hz 检查" 1 "固定 240Hz（无 VRR 冲突）"
  fi

  echo
  echo " 体检汇总：发现 $warns 项待完善/可优化项。"
  echo "=================================================================="
  HEALTH_SUMMARY="$summary"
  HEALTH_WARNS="$warns"
}

# ==============================================================================
# 2. 核心动作：安全构建/升级 EFI（绝不破坏 Windows/Ubuntu，自动继承真实 SMBIOS）
# ==============================================================================
deploy_efi_core() {
  local target_mode="$1"  # esp | desktop
  local profile="${2:-full}"

  local work
  work="$(mktemp -d /tmp/omen8f06-efi.XXXXXX)"
  local stage="$work/EFI"

  echo
  echo "==> [EFI 1/4] 复制 OpenCore 1.0.9 (8F06) 黄金模板..."
  COPYFILE_DISABLE=1 cp -RX "$EFI_TEMPLATE" "$stage"
  rm -f "$stage/OC/Kexts/README.md"

  echo "==> [EFI 2/4] 自动拉取 macOS 26.7.3 全部驱动与 NullMothSafe.efi 急救工具（智能镜像容错）..."
  fetch_kexts_smart "$stage/OC/Kexts" "$profile" || { rm -rf "$work"; return 1; }

  # 拉取官方 NullMothSafe.efi（防装完驱动首启卡死急救）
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
  if [ "$has_safe" -eq 0 ]; then
    rm -f "$stage/OC/Tools/NullMothSafe.efi"
    echo "  [WARN] NullMothSafe.efi 下载跳过（不影响核心启动）"
  fi

  local esp_dev="" esp_mnt="" old_cfg=""
  if [ "$target_mode" = "esp" ]; then
    ensure_sudo
    esp_dev="$(diskutil list internal physical | awk '/EFI/ {print $NF; exit}')"
    [ -n "$esp_dev" ] || { echo "[ERR] 未找到内置磁盘 ESP 分区"; rm -rf "$work"; return 1; }
    esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
    if [ -z "$esp_mnt" ]; then
      run_root diskutil mount "$esp_dev" >/dev/null
      esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
    fi
    [ -n "$esp_mnt" ] && [ -d "$esp_mnt" ] || { echo "[ERR] 无法挂载 $esp_dev"; rm -rf "$work"; return 1; }
    [ -f "$esp_mnt/EFI/OC/config.plist" ] && old_cfg="$esp_mnt/EFI/OC/config.plist"
  fi

  echo "==> [EFI 3/4] 自动保留原真实 SMBIOS（或生成新随机 SMBIOS）并校验..."
  python3 - "$stage/OC/config.plist" "$old_cfg" "$has_safe" <<'PY'
import os, plistlib, secrets, sys, uuid
stage_cfg, old_cfg, has_safe = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
d = plistlib.load(open(stage_cfg, "rb"))
gen = d["PlatformInfo"]["Generic"]
inherited = False
if old_cfg and os.path.isfile(old_cfg):
    try:
        old = plistlib.load(open(old_cfg, "rb"))
        og = old.get("PlatformInfo", {}).get("Generic", {})
        sn = og.get("SystemSerialNumber", "")
        if sn and sn != "C02XXXXXXXXXX" and not sn.startswith("0000"):
            for k in ("SystemSerialNumber", "MLB", "SystemUUID", "ROM"):
                if k in og: gen[k] = og[k]
            inherited = True
            print("  [OK] 已无缝继承你本机原有 SMBIOS（Apple ID / iMessage 不断连）")
    except Exception as e:
        print("  [WARN] 读取原 SMBIOS 失败，改为自动生成:", e)
if not inherited:
    abc = "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789"
    gen["SystemSerialNumber"] = "C02" + "".join(secrets.choice(abc) for _ in range(5)) + "ML7H"
    gen["MLB"] = "C02" + "".join(secrets.choice(abc) for _ in range(10)) + "0001"
    gen["SystemUUID"] = str(uuid.uuid4()).upper()
    rom = bytearray(secrets.token_bytes(6))
    rom[0] = (rom[0] & 0xFE) | 0x02
    gen["ROM"] = bytes(rom)
    print(f"  [OK] 已自动生成本机独立 SMBIOS: {gen['SystemSerialNumber']}")
if has_safe:
    tools = d.setdefault("Misc", {}).setdefault("Tools", [])
    if not any(t.get("Path") == "NullMothSafe.efi" for t in tools):
        tools.append({
            "Arguments": "",
            "Auxiliary": True,
            "Comment": "NullMoth 1401 emergency recovery tool (boot without NVIDIA driver)",
            "Enabled": True,
            "Flavour": "Auto",
            "FullNvramAccess": False,
            "Name": "1401: NullMothSafe Recovery",
            "Path": "NullMothSafe.efi",
            "RealPath": False,
            "TextMode": False,
        })
plistlib.dump(d, open(stage_cfg, "wb"), sort_keys=False)
PY
  plutil -lint "$stage/OC/config.plist"

  echo "==> [EFI 4/4] 写入目标 ($target_mode)..."
  if [ "$target_mode" = "desktop" ]; then
    local out_dir="$DESKTOP/OMEN-8F06-EFI/EFI"
    mkdir -p "$(dirname "$out_dir")"
    rm -rf "$out_dir"
    COPYFILE_DISABLE=1 cp -RX "$stage" "$out_dir"
    find "$out_dir" -name '._*' -delete 2>/dev/null || true
    if [ -d "$REPO_ROOT/installer/recovery-kit" ]; then
      rm -rf "$DESKTOP/OMEN-8F06-EFI/RecoveryKit"
      COPYFILE_DISABLE=1 cp -RX "$REPO_ROOT/installer/recovery-kit" "$DESKTOP/OMEN-8F06-EFI/RecoveryKit"
      echo "  [OK] 已附带 RecoveryKit（联网 / 黑屏急救包）至: $DESKTOP/OMEN-8F06-EFI/RecoveryKit"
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
    echo "  [OK] 本机 ESP 已安全更新（Windows / Ubuntu 引导完好保留）！"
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
  # 1. 修复蓝牙 NVRAM
  run_root nvram bluetoothExternalDongleFailed=%00 2>/dev/null || true
  run_root nvram bluetoothInternalControllerInfo=%00%00%00%00%00%00%00%00%00%00%00%00%00%00 2>/dev/null || true
  echo "  [OK] 已写入 BlueToolFixup 所需蓝牙 NVRAM 键值"

  # 2. 清理 nvrm610.conf 已知导致掉帧/闪烁的实验参数
  local nvconf="/Library/GPUBundles/nvmtl/nvrm610.conf"
  if [ -f "$nvconf" ] && grep -qE "NVMTL_TILE_SHADING=1|NVMTL_GPU_ICB=1|NVK_HWRT_QUERY=1|NVMTL_GAME_GPU_PRIORITY=1|NVMTL_ASYNC_.*=0" "$nvconf"; then
    local bk="/tmp/nvrm610.conf.bak.$(date +%Y%m%d-%H%M%S)"
    run_root cp "$nvconf" "$bk"
    run_root sed -i '' -E '/^(NVMTL_TILE_SHADING|NVMTL_GPU_ICB|NVK_HWRT_QUERY|NVMTL_GAME_GPU_PRIORITY|NVMTL_ASYNC_)/d' "$nvconf"
    echo "  [OK] 已清理 $nvconf 中导致掉帧与 Electron 闪烁的实验参数（备份：$bk）"
  else
    echo "  [OK] $nvconf 无需清理"
  fi

  # 3. 关闭 Dock 放大防止 240Hz HiDPI 掉帧（作用于实际登录用户）
  if [ -n "${SUDO_USER:-}" ] && [ "$(id -u)" -eq 0 ]; then
    sudo -u "$SUDO_USER" defaults write com.apple.dock magnification -bool false 2>/dev/null || true
    sudo -u "$SUDO_USER" killall Dock 2>/dev/null || true
  else
    defaults write com.apple.dock magnification -bool false 2>/dev/null || true
    killall Dock 2>/dev/null || true
  fi
  echo "  [OK] 已关闭 Dock 放大动画（消除高刷 HiDPI 掉帧）"

  # 4. 重载 CoreAudio（麦克风/声音生效）
  run_root killall coreaudiod 2>/dev/null || true
  echo "  [OK] 已刷新系统音频守护 coreaudiod"
}

# ==============================================================================
# 4. 一键从桌面备份回滚 EFI
# ==============================================================================
rollback_esp_from_backup() {
  local zips=()
  while IFS= read -r f; do
    [ -n "$f" ] && zips+=("$f")
  done < <(ls -t "$DESKTOP"/EFI-backup-*.zip 2>/dev/null || true)

  if [ "${#zips[@]}" -eq 0 ]; then
    gui_alert "桌面未找到任何 EFI-backup-*.zip 备份文件。"
    return
  fi

  local names_list=""
  for z in "${zips[@]}"; do
    names_list+="$(basename "$z")"$'\n'
  done

  local picked
  picked="$(osascript - "$TITLE" "$names_list" <<'APPLESCRIPT' 2>/dev/null || echo ""
on run argv
  set rawList to paragraphs of (item 2 of argv)
  set cleanList to {}
  repeat with s in rawList
    if (length of (s as text)) > 0 then set end of cleanList to (s as text)
  end repeat
  set r to choose from list cleanList with title (item 1 of argv) with prompt "选择要恢复到本机 ESP 的备份包："
  if r is false then return ""
  return item 1 of r
end run
APPLESCRIPT
)"
  [ -n "$picked" ] || return
  gui_confirm "确定将桌面备份「$picked」还原回本机 ESP 吗？" || return

  ensure_sudo
  local esp_dev esp_mnt
  esp_dev="$(diskutil list internal physical | awk '/EFI/ {print $NF; exit}')"
  esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
  if [ -z "$esp_mnt" ]; then
    run_root diskutil mount "$esp_dev" >/dev/null
    esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
  fi

  local tmp
  tmp="$(mktemp -d /tmp/omen8f06-restore.XXXXXX)"
  unzip -q "$DESKTOP/$picked" -d "$tmp"
  [ -d "$tmp/EFI/OC" ] || { rm -rf "$tmp"; gui_alert "该备份包内缺少 EFI/OC 目录，已中止还原。"; return 1; }
  run_root rm -rf "$esp_mnt/EFI/OC" "$esp_mnt/EFI/BOOT"
  COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/OC" "$esp_mnt/EFI/OC"
  [ -d "$tmp/EFI/BOOT" ] && COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/BOOT" "$esp_mnt/EFI/BOOT"
  [ -d "$tmp/EFI/Boot" ] && COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/Boot" "$esp_mnt/EFI/BOOT"
  run_root find "$esp_mnt/EFI/OC" -name '._*' -delete 2>/dev/null || true
  rm -rf "$tmp"
  gui_alert "✅ 已成功从「$picked」恢复本机 ESP！重启后生效。"
}

# ==============================================================================
# 5. 各子模块安装封装
# ==============================================================================
install_module_by_name() {
  local item="$1"
  ensure_sudo
  case "$item" in
    *"升级本机 EFI"*)
      deploy_efi_core "esp" "full"
      ;;
    *"导出完整 EFI 到桌面"*)
      deploy_efi_core "desktop" "full"
      ;;
    *"内置双麦"*)
      echo "==> 安装内置双麦与 Siri 驱动 (Game-5040/acp6x-pdm-macos)..."
      run_root bash "$REPO_ROOT/mic/install.sh"
      ;;
    *"Zfan 3.1.1"*)
      echo "==> 安装 Zfan 3.1.1 散热/功耗/频率/GPU 遥测控制中心 (xiaoyizpast)..."
      run_root bash "$REPO_ROOT/zfan/setup.sh"
      ;;
    *"240Hz"*)
      echo "==> 安装内屏 240Hz Retina HiDPI 缩放与防掉帧配置 (xiaoyizpast)..."
      run_root bash "$REPO_ROOT/tools/display-hidpi/install.sh"
      ;;
    *"亮度记忆"*)
      echo "==> 安装硬件背光重启记忆守护 (Game-5040)..."
      run_root bash "$REPO_ROOT/tools/brightness/install.sh"
      ;;
    *"连续互通相机"*)
      echo "==> 安装连续互通相机特效与无线桌上视角垫片 (Game-5040)..."
      if [ -n "${SUDO_USER:-}" ] && [ "$(id -u)" -eq 0 ]; then
        sudo -u "$SUDO_USER" -H bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh"
      else
        bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh"
      fi
      ;;
    *"扬声器 10 段 EQ"*)
      echo "==> 安装扬声器 10 段系统级均衡器 (xiaoyizpast)..."
      run_root bash "$REPO_ROOT/audio/install.sh"
      ;;
    *"一键排障修复"*)
      fix_common_issues
      ;;
  esac
}

run_one_click_full() {
  ensure_sudo
  echo
  echo "🚀 开始执行「一键满血全自动完善」..."
  deploy_efi_core "esp" "full"
  run_root bash "$REPO_ROOT/mic/install.sh"
  run_root bash "$REPO_ROOT/zfan/setup.sh"
  run_root bash "$REPO_ROOT/tools/display-hidpi/install.sh"
  run_root bash "$REPO_ROOT/tools/brightness/install.sh"
  if [ -n "${SUDO_USER:-}" ] && [ "$(id -u)" -eq 0 ]; then
    sudo -u "$SUDO_USER" -H bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh"
  else
    bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh"
  fi
  fix_common_issues
  run_health_check
}

# ==============================================================================
# 主入口：命令行快速模式 / 懒人图形向导模式
# ==============================================================================
case "${1:-}" in
  --check)
    run_health_check
    exit 0
    ;;
  --auto)
    run_one_click_full
    exit 0
    ;;
  --efi-desktop)
    deploy_efi_core "desktop" "full"
    exit 0
    ;;
  --efi-esp)
    deploy_efi_core "esp" "full"
    exit 0
    ;;
  --fix-common)
    fix_common_issues
    exit 0
    ;;
  --rollback-file)
    zip_path="${2:?missing backup zip path}"
    [ -f "$zip_path" ] || { echo "[ERR] 找不到备份包: $zip_path"; exit 1; }
    ensure_sudo
    esp_dev="$(diskutil list internal physical | awk '/EFI/ {print $NF; exit}')"
    esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
    if [ -z "$esp_mnt" ]; then
      run_root diskutil mount "$esp_dev" >/dev/null
      esp_mnt="$(diskutil info "$esp_dev" | awk -F': *' '/Mount Point:/ {print $2}')"
    fi
    tmp="$(mktemp -d /tmp/omen8f06-restore.XXXXXX)"
    unzip -q "$zip_path" -d "$tmp"
    [ -d "$tmp/EFI/OC" ] || { rm -rf "$tmp"; echo "[ERR] 备份包缺少 EFI/OC"; exit 1; }
    run_root rm -rf "$esp_mnt/EFI/OC" "$esp_mnt/EFI/BOOT"
    COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/OC" "$esp_mnt/EFI/OC"
    [ -d "$tmp/EFI/BOOT" ] && COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/BOOT" "$esp_mnt/EFI/BOOT"
    [ -d "$tmp/EFI/Boot" ] && COPYFILE_DISABLE=1 run_root cp -RX "$tmp/EFI/Boot" "$esp_mnt/EFI/BOOT"
    run_root find "$esp_mnt/EFI/OC" -name '._*' -delete 2>/dev/null || true
    rm -rf "$tmp"
    echo "  [OK] 已成功从 $(basename "$zip_path") 还原本机 ESP！"
    exit 0
    ;;
  --run-batch)
    shift
    ensure_sudo
    for task in "$@"; do
      case "$task" in
        efi-esp)     deploy_efi_core "esp" "full" ;;
        efi-desktop) deploy_efi_core "desktop" "full" ;;
        mic)         run_root bash "$REPO_ROOT/mic/install.sh" ;;
        zfan)        run_root bash "$REPO_ROOT/zfan/setup.sh" ;;
        hidpi)       run_root bash "$REPO_ROOT/tools/display-hidpi/install.sh" ;;
        brightness)  run_root bash "$REPO_ROOT/tools/brightness/install.sh" ;;
        cam-caps)
          if [ -n "${SUDO_USER:-}" ] && [ "$(id -u)" -eq 0 ]; then
            sudo -u "$SUDO_USER" -H bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh"
          else
            bash "$REPO_ROOT/drivers/continuity-camera-caps/src/install.sh"
          fi
          ;;
        audio-eq)    run_root bash "$REPO_ROOT/audio/install.sh" ;;
        fix-common)  fix_common_issues ;;
        verbose)     run_root bash "$REPO_ROOT/tools/boot-verbose/boot-verbose.sh" ;;
      esac
    done
    exit 0
    ;;
esac

# 默认启动原生图形向导（供双击 .command 使用）
clear 2>/dev/null || true
run_health_check

while true; do
  ACTION="$(osascript - "$TITLE" "$HEALTH_WARNS" <<'APPLESCRIPT' 2>/dev/null || echo ""
on run argv
  set warns to item 2 of argv
  set opts to {¬
    "🚀 一键满血全自动完善（最推荐小白 · 升级EFI + 装齐核心模块 + 防闪烁修复）", ¬
    "🧩 自由勾选要安装的模块（多选界面 · 可按需单装任意功能）", ¬
    "📦 仅在桌面生成一份完整 EFI（不触碰硬盘 ESP，适合做备份或装机 U 盘）", ¬
    "🩺 仅一键排障修复（清闪烁参数 / 修蓝牙 NVRAM / 关 Dock 掉帧 / 刷新音频）", ¬
    "⏪ 从桌面备份一键还原 EFI（改坏配置随时秒退回）", ¬
    "🔍 重新查看全系统体检报告"}
  set r to choose from list opts with title (item 1 of argv) with prompt ("当前体检发现 " & warns & " 项可完善内容。请直接点选下一步操作（取消即退出）：") default items {item 1 of opts}
  if r is false then return ""
  return item 1 of r
end run
APPLESCRIPT
)"

  [ -n "$ACTION" ] || { echo "已退出向导。"; exit 0; }

  case "$ACTION" in
    *"一键满血"*)
      if gui_confirm "即将执行「一键满血全自动完善」：

1. 自动整盘备份原 ESP 到桌面，非破坏性升级最新 26.7.3 EFI（保留 Windows/Ubuntu 与你的真实序列号）
2. 一键安装：内置双麦 / Zfan 3.1.1 / 240Hz Retina HiDPI / 亮度重启记忆 / 连续互通相机特效垫片
3. 自动清理已知掉帧与 Electron 闪烁雷区

确认开始吗？"; then
        run_one_click_full
        gui_alert "🎉 全部核心驱动与系统优化已完成！

建议现在重启电脑让所有新内核驱动、240Hz HiDPI 与连续互通补丁全面生效。
（如尚未安装 NVIDIA 显卡驱动，请先运行 NullMoth 1401 安装 3.4.1）"
      fi
      ;;
    *"自由勾选"*)
      SELECTED="$(osascript - "$TITLE" <<'APPLESCRIPT' 2>/dev/null || echo ""
on run argv
  set itemsList to {¬
    "升级本机 EFI（自动备份 + 继承序列号 + 保留双系统）", ¬
    "导出完整 EFI 到桌面（不触碰本机硬盘）", ¬
    "安装 内置双麦与 Siri 驱动（Game-5040）", ¬
    "安装 Zfan 3.1.1 散热/功耗/频率/GPU 遥测控制中心（xiaoyizpast）", ¬
    "安装 内屏 240Hz Retina HiDPI 缩放（xiaoyizpast）", ¬
    "安装 硬件背光重启记忆守护（Game-5040）", ¬
    "安装 连续互通相机特效与无线桌上视角垫片（Game-5040）", ¬
    "安装 扬声器 10 段系统级 EQ（xiaoyizpast，可选）", ¬
    "运行 一键排障修复（清闪烁参数 / 修蓝牙 / 刷新音频）"}
  set r to choose from list itemsList with title (item 1 of argv) with prompt "按住 Command ⌘ 可多选需要执行的项目：" default items {item 3 of itemsList, item 4 of itemsList, item 5 of itemsList} with multiple selections allowed
  if r is false then return ""
  set text item delimiters to linefeed
  return r as text
end run
APPLESCRIPT
)"
      if [ -n "$SELECTED" ]; then
        while IFS= read -r mod; do
          [ -n "$mod" ] && install_module_by_name "$mod"
        done <<< "$SELECTED"
        run_health_check
        gui_alert "✅ 所选模块已全部执行完成！如有更新 EFI 或内核驱动，请重启生效。"
      fi
      ;;
    *"导出"*"桌面"*|*"仅在桌面生成"*)
      deploy_efi_core "desktop" "full"
      open "$DESKTOP/OMEN-8F06-EFI" 2>/dev/null || true
      gui_alert "✅ 完整 EFI 已导出至桌面 OMEN-8F06-EFI 文件夹！"
      ;;
    *"一键排障"*)
      fix_common_issues
      run_health_check
      gui_alert "✅ 常见雷区排障修复完成！"
      ;;
    *"一键还原"*)
      rollback_esp_from_backup
      ;;
    *"重新查看"*)
      run_health_check
      gui_alert "$HEALTH_SUMMARY"
      ;;
  esac
done
