#!/bin/bash
# 卸载 AMD ACP6x PDM 内置麦克风驱动
set -euo pipefail

GRN=$'\033[32m'; YLW=$'\033[33m'; RST=$'\033[0m'
ok()   { printf "%s✔%s %s\n" "$GRN" "$RST" "$*"; }
warn() { printf "%s!%s %s\n" "$YLW" "$RST" "$*"; }

[[ $EUID -eq 0 ]] || exec sudo -E bash "$0" "$@"

if [[ -d /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver ]]; then
  rm -rf /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver
  launchctl kickstart -k system/com.apple.audio.coreaudiod 2>/dev/null || killall coreaudiod 2>/dev/null || true
  ok "已移除 /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver"
fi

ESP=""
if diskutil info disk0s1 2>/dev/null | grep -qiE 'Partition Type:.*EFI'; then
  ESP="disk0s1"
else
  ESP="$(diskutil list internal physical | awk '/EFI/{print $NF; exit}')"
fi

if [[ -n "$ESP" ]]; then
  EFI_VOL="$(diskutil info "$ESP" | awk -F': *' '/Mount Point:/{print $2}')"
  if [[ -z "$EFI_VOL" ]]; then
    diskutil mount "$ESP" >/dev/null 2>&1 || true
    EFI_VOL="$(diskutil info "$ESP" | awk -F': *' '/Mount Point:/{print $2}')"
  fi
  CFG="$EFI_VOL/EFI/OC/config.plist"
  if [[ -f "$CFG" ]]; then
    PB=/usr/libexec/PlistBuddy
    i=0
    while bp="$($PB -c "Print :Kernel:Add:$i:BundlePath" "$CFG" 2>/dev/null)"; do
      if [[ "$bp" == "ACPCapture.kext" ]]; then
        $PB -c "Delete :Kernel:Add:$i" "$CFG"
        ok "已从 config.plist 移除 ACPCapture.kext 条目"
        break
      fi
      i=$((i + 1))
    done
    rm -rf "$EFI_VOL/EFI/OC/Kexts/ACPCapture.kext"
    /usr/bin/plutil -lint "$CFG" >/dev/null && ok "config.plist 校验通过"
    sync
  else
    warn "未找到 config.plist，跳过 EFI 清理"
  fi
fi

echo "卸载完成，重启后完全生效。"
