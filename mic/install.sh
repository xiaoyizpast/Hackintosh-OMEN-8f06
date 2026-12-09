#!/bin/bash
# 一键安装 AMD ACP6x PDM 内置麦克风驱动（HP OMEN 8F06）
# 驱动原作者：Game-5040 (https://github.com/Game-5040/acp6x-pdm-macos, MIT License)
set -euo pipefail

RED=$'\033[31m'; GRN=$'\033[32m'; YLW=$'\033[33m'; RST=$'\033[0m'
ok()   { printf "%s✔%s %s\n" "$GRN" "$RST" "$*"; }
warn() { printf "%s!%s %s\n" "$YLW" "$RST" "$*"; }
die()  { printf "%s✘ %s%s\n" "$RED" "$*" "$RST" >&2; exit 1; }

[[ $EUID -eq 0 ]] || exec sudo -E bash "$0" "$@"

HERE="$(cd "$(dirname "$0")" && pwd)"
TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(dscl . -read "/Users/$TARGET_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
[[ -n "$TARGET_HOME" ]] || TARGET_HOME="/Users/$TARGET_USER"
TMP="$(mktemp -d /tmp/omen-mic.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

KEXT_SRC="$HERE/ACPCapture.kext"
DRV_SRC="$HERE/ACPMicPlugin.driver"
[[ -d "$KEXT_SRC" && -d "$DRV_SRC" ]] || die "缺少 ACPCapture.kext 或 ACPMicPlugin.driver"

# 1. 检测 AMD ACP 设备
if ioreg -rc IOPCIDevice -n ACP -l 2>/dev/null | grep -q 'pci1022,15e2'; then
  ok "检测到 AMD ACP (pci1022,15e2)"
else
  warn "未检测到 pci1022,15e2，本驱动仅适用于 AMD ACP6x 平台"
fi

# 2. 定位并挂载 ESP（兼容任意卷标：NO NAME / EFI / SYSTEM 等）
ESP=""
if diskutil info disk0s1 2>/dev/null | grep -qiE 'Partition Type:.*EFI'; then
  ESP="disk0s1"
else
  ESP="$(diskutil list internal physical | awk '/EFI/{print $NF; exit}')"
fi
[[ -n "$ESP" ]] || die "找不到内置硬盘 EFI 分区"

EFI_VOL="$(diskutil info "$ESP" | awk -F': *' '/Mount Point:/{print $2}')"
if [[ -z "$EFI_VOL" ]]; then
  diskutil mount "$ESP" >/dev/null || die "挂载 $ESP 失败"
  EFI_VOL="$(diskutil info "$ESP" | awk -F': *' '/Mount Point:/{print $2}')"
fi
CFG="$EFI_VOL/EFI/OC/config.plist"
[[ -f "$CFG" ]] || die "在 $EFI_VOL ($ESP) 未找到 EFI/OC/config.plist"
ok "ESP: $ESP -> $EFI_VOL"

# 3. 备份 EFI
BACKUP="$TARGET_HOME/Desktop/EFI-backup-mic-$(date +%Y%m%d-%H%M%S).zip"
(cd "$EFI_VOL" && zip -qr "$BACKUP" EFI)
chown "$TARGET_USER:staff" "$BACKUP" 2>/dev/null || true
ok "已备份 EFI -> $BACKUP"
cp -p "$CFG" "$TMP/config.plist.orig"

# 4. 复制 ACPCapture.kext 到 EFI/OC/Kexts/ 并逐文件校验大小
DST_KEXT="$EFI_VOL/EFI/OC/Kexts/ACPCapture.kext"
mkdir -p "$EFI_VOL/EFI/OC/Kexts"
rm -rf "$DST_KEXT"
COPYFILE_DISABLE=1 cp -RX "$KEXT_SRC" "$DST_KEXT"
find "$DST_KEXT" -name '._*' -delete 2>/dev/null || true
xattr -dr com.apple.quarantine "$DST_KEXT" 2>/dev/null || true

if ! diff -u \
  <(cd "$KEXT_SRC" && find . -type f ! -name '.DS_Store' ! -name '._*' -exec stat -f '%z %N' {} \; | sort) \
  <(cd "$DST_KEXT" && find . -type f ! -name '.DS_Store' ! -name '._*' -exec stat -f '%z %N' {} \; | sort); then
  rm -rf "$DST_KEXT"
  die "ACPCapture.kext 复制到 FAT32 后校验失败，已清理"
fi
ok "ACPCapture.kext 已复制到 EFI/OC/Kexts/ 且逐文件校验通过"

# 5. 更新 config.plist（优先用 PlistBuddy，无需依赖 python3/CLT）
PB=/usr/libexec/PlistBuddy
IDX=""
i=0
while bp="$($PB -c "Print :Kernel:Add:$i:BundlePath" "$CFG" 2>/dev/null)"; do
  if [[ "$bp" == "ACPCapture.kext" ]]; then
    IDX="$i"
    break
  fi
  i=$((i + 1))
done

if [[ -n "$IDX" ]]; then
  $PB -c "Set :Kernel:Add:$IDX:Enabled true" "$CFG"
  $PB -c "Set :Kernel:Add:$IDX:Arch x86_64" "$CFG"
  $PB -c "Set :Kernel:Add:$IDX:MinKernel 25.0.0" "$CFG"
else
  $PB -c "Add :Kernel:Add:$i dict" "$CFG"
  $PB -c "Add :Kernel:Add:$i:Arch string x86_64" "$CFG"
  $PB -c "Add :Kernel:Add:$i:BundlePath string ACPCapture.kext" "$CFG"
  $PB -c "Add :Kernel:Add:$i:Comment string AMD ACP6x PDM built-in microphone (Game-5040/acp6x-pdm-macos, MIT)" "$CFG"
  $PB -c "Add :Kernel:Add:$i:Enabled bool true" "$CFG"
  $PB -c "Add :Kernel:Add:$i:ExecutablePath string Contents/MacOS/ACPCapture" "$CFG"
  $PB -c "Add :Kernel:Add:$i:MaxKernel string" "$CFG"
  $PB -c "Add :Kernel:Add:$i:MinKernel string 25.0.0" "$CFG"
  $PB -c "Add :Kernel:Add:$i:PlistPath string Contents/Info.plist" "$CFG"
fi

if ! /usr/bin/plutil -lint "$CFG" >/dev/null; then
  cp -p "$TMP/config.plist.orig" "$CFG"
  rm -rf "$DST_KEXT"
  die "config.plist 语法校验失败，已自动回滚"
fi
sync
ok "config.plist 更新并校验通过"

# 6. 安装 CoreAudio HAL 插件
rm -rf /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver
cp -R "$DRV_SRC" /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver
xattr -dr com.apple.quarantine /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver 2>/dev/null || true
chown -R root:wheel /Library/Audio/Plug-Ins/HAL/ACPMicPlugin.driver
launchctl kickstart -k system/com.apple.audio.coreaudiod 2>/dev/null || killall coreaudiod 2>/dev/null || true
ok "ACPMicPlugin.driver 已安装并重载 coreaudiod"

echo ""
echo "安装完成！请重启一次使 ACPCapture.kext 生效。"
echo "重启后验证："
echo "  kmutil showloaded | grep ACPCapture"
echo "  system_profiler SPAudioDataType | grep -A5 'AMD ACP PDM'"
echo "驱动来源：Game-5040/acp6x-pdm-macos (MIT)"
