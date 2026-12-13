#!/bin/bash
# 将 Macos setup tool.app (v2.2.0) 打包为自包含 macOS 安装镜像 (.dmg)
# 内置全部 8F06 EFI 模板、多系统 UEFI 扫描器 (detect-os-entries.py)、零 API 限流 fetch-kexts.py、
# RecoveryKit、Zfan 3.2.0、内置双麦、240Hz HiDPI、亮度记忆、相机特效与避坑文档。
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
APP_SRC="$HERE/Macos setup tool.app"

bash "$HERE/build-app.sh"
if [ ! -d "$REPO/zfan/Zfan.app" ]; then
  echo "==> 编译配套 Zfan.app 以内置进自包含安装包..."
  bash "$REPO/zfan/build.sh"
fi

VER="$(defaults read "$APP_SRC/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "2.2.0")"
VOL_NAME="Macos setup tool $VER"
OUT_DMG="$HERE/Macos-setup-tool-${VER}-macos.dmg"

STAGE="$(mktemp -d /tmp/macos-setup-tool-dmg.XXXXXX)"
RW_DMG="/tmp/macos-setup-tool-rw-$$.dmg"
MNT=""
cleanup() {
  [ -n "$MNT" ] && [ -d "$MNT" ] && hdiutil detach "$MNT" -force >/dev/null 2>&1 || true
  rm -rf "$STAGE" "$RW_DMG"
}
trap cleanup EXIT

echo "==> [1/4] 组装自包含 Macos setup tool.app ($VER)..."
BUNDLE="$STAGE/Macos setup tool.app"
COPYFILE_DISABLE=1 cp -RX "$APP_SRC" "$BUNDLE"

PAYLOAD="$BUNDLE/Contents/Resources/payload"
mkdir -p "$PAYLOAD/boards/8F06" "$PAYLOAD/installer/macos" "$PAYLOAD/zfan"

COPYFILE_DISABLE=1 cp -RX "$REPO/boards/8F06/EFI"          "$PAYLOAD/boards/8F06/EFI"
COPYFILE_DISABLE=1 cp -RX "$REPO/tools"                    "$PAYLOAD/tools"
COPYFILE_DISABLE=1 cp -RX "$REPO/mic"                      "$PAYLOAD/mic"
COPYFILE_DISABLE=1 cp -RX "$REPO/audio"                    "$PAYLOAD/audio"
COPYFILE_DISABLE=1 cp -RX "$REPO/drivers"                  "$PAYLOAD/drivers"
COPYFILE_DISABLE=1 cp -RX "$REPO/docs"                     "$PAYLOAD/docs"
COPYFILE_DISABLE=1 cp -RX "$REPO/installer/recovery-kit"   "$PAYLOAD/installer/recovery-kit"
COPYFILE_DISABLE=1 cp "$REPO/installer/macos/omen-8f06-assistant.sh" "$PAYLOAD/installer/macos/"
COPYFILE_DISABLE=1 cp "$REPO/installer/macos/detect-os-entries.py"   "$PAYLOAD/installer/macos/"
COPYFILE_DISABLE=1 cp "$REPO/fetch-kexts.py" "$REPO/CREDITS.md" "$REPO/LICENSE" "$PAYLOAD/"

for item in Zfan.app kext bin boot src assets setup.sh build.sh README.md; do
  [ -e "$REPO/zfan/$item" ] && COPYFILE_DISABLE=1 cp -RX "$REPO/zfan/$item" "$PAYLOAD/zfan/$item"
done

find "$BUNDLE" -name '._*' -o -name '.DS_Store' | xargs rm -f 2>/dev/null || true
codesign --force --deep --sign - --timestamp=none "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"

ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/使用说明 - Read Me.txt" <<'TXT'
Macos setup tool v2.2.0 (HP OMEN 16 · Board 8F06 · macOS 26.7.3)
================================================================

English:
1. Drag "Macos setup tool.app" into "Applications" and double-click to launch.
2. Features:
   - 14-item Health & Anti-Pitfall Radar
   - Multi-OS Auto-Detection & OpenCore Boot Entries (auto-derives exact UEFI
     DevicePaths for Windows bootmgfw-orig.efi / bootmgfw.efi & Ubuntu/Linux;
     never drops existing Misc.Entries, AWDL Wi-Fi, UTBMap, or real SMBIOS)
   - One-Click EFI Upgrade & Full Setup (Zfan 3.2.0, Dual Mic, 240Hz HiDPI,
     Backlight Persistence, Continuity Camera Caps)
   - Zero GitHub API 403 rate limits & instant rollback from Desktop backups

简体中文：
1. 将「Macos setup tool.app」拖入右侧「Applications（应用程序）」后双击运行。
2. 核心功能：
   - 14 项系统体检与防闪烁雷达
   - 全盘多操作系统自动检测并写入 OpenCore 引导项（精确推导 Windows
     bootmgfw-orig.efi / bootmgfw.efi 及 Ubuntu/Linux 的 UEFI DevicePath，
     100% 保留原有 Misc.Entries、AWDL 隔空投送网卡、UTBMap 与真实 SMBIOS）
   - 一键升级 EFI 与满血配置（内置 Zfan 3.2.0、双麦、240Hz HiDPI、亮度记忆、相机特效）
   - 彻底免疫 GitHub API 403 限流，内置桌面备份一键无损回滚

Repository: https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06
Co-maintained by @xiaoyizpast & @Game-5040 (MIT License)
TXT

echo "==> [2/4] 创建可写临时镜像并设置卷图标..."
rm -f "$OUT_DMG" "$RW_DMG"
hdiutil create -srcfolder "$STAGE" -volname "$VOL_NAME" -fs HFS+ -format UDRW -ov "$RW_DMG" >/dev/null

MNT="/Volumes/$VOL_NAME"
hdiutil attach "$RW_DMG" -mountpoint "$MNT" -nobrowse -quiet
if [ -f "$HERE/app/AppIcon.icns" ]; then
  cp "$HERE/app/AppIcon.icns" "$MNT/.VolumeIcon.icns"
  SetFile -c icnC "$MNT/.VolumeIcon.icns" 2>/dev/null || true
  SetFile -a C "$MNT" 2>/dev/null || true
fi
sync
hdiutil detach "$MNT" -quiet
MNT=""

echo "==> [3/4] 压缩为只读 UDZO DMG..."
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT_DMG" >/dev/null

echo "==> [4/4] 校验镜像完整性..."
hdiutil verify "$OUT_DMG"
shasum -a 256 "$OUT_DMG"
ls -lh "$OUT_DMG"
