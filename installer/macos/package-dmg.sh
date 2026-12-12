#!/bin/bash
# 将 Macos setup tool.app 打包为自包含 macOS 安装镜像 (.dmg)
# 打包后的 App 内置全部 8F06 EFI 模板、驱动清单、RecoveryKit、Zfan 3.1.1、麦克风、HiDPI、亮度记忆与避坑文档，
# 拖入「应用程序」后即可完全脱离源码仓库独立运行！
# 用法：bash installer/macos/package-dmg.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
APP_SRC="$HERE/Macos setup tool.app"

# 1. 确保主 App 与 Zfan.app 均已编译
bash "$HERE/build-app.sh"
if [ ! -d "$REPO/zfan/Zfan.app" ]; then
  echo "==> 编译配套 Zfan.app 以内置进自包含安装包..."
  bash "$REPO/zfan/build.sh"
fi

VER="$(defaults read "$APP_SRC/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "2.1.0")"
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
COPYFILE_DISABLE=1 cp "$REPO/fetch-kexts.py" "$REPO/CREDITS.md" "$REPO/LICENSE" "$PAYLOAD/"

# 精简复制 Zfan 完整安装所需组件（不含 .dmg 避免套娃）
for item in Zfan.app kext bin boot src assets setup.sh build.sh README.md; do
  [ -e "$REPO/zfan/$item" ] && COPYFILE_DISABLE=1 cp -RX "$REPO/zfan/$item" "$PAYLOAD/zfan/$item"
done

# 清理隐藏元数据并深度 ad-hoc 签名
find "$BUNDLE" -name '._*' -o -name '.DS_Store' | xargs rm -f 2>/dev/null || true
codesign --force --deep --sign - --timestamp=none "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"

ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/使用说明 - Read Me.txt" <<'TXT'
Macos setup tool (HP OMEN 16 · Board 8F06 · macOS 26.7.3)
=========================================================

English:
1. Drag "Macos setup tool.app" into "Applications" (or run directly).
2. Open it to run the 14-item Health & Anti-Pitfall Radar, upgrade EFI
   (auto-backups ESP, inherits your real SMBIOS, preserves Windows/Ubuntu),
   install Built-in Mic / Zfan 3.1.1 / 240Hz HiDPI / Backlight / Camera Caps,
   export EFI + RecoveryKit, or roll back from Desktop backups.

简体中文：
1. 将「Macos setup tool.app」拖入右侧「Applications（应用程序）」文件夹即可安装。
2. 双击打开即可使用 14 项体检与防闪烁雷达、一键升级 26.7.3 EFI（自动备份、
   无缝继承你的真实序列号、保留 Windows/Ubuntu 引导）、一键装齐内置双麦 /
   Zfan 3.1.1 / 240Hz HiDPI / 亮度记忆 / 相机特效、导出 RecoveryKit 或一键回滚。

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
