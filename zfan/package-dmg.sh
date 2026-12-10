#!/bin/bash
# 将 Zfan.app (3.0.0) 打包为标准 macOS 安装镜像 Zfan-3.0.0-macos.dmg
# 用法：bash zfan/package-dmg.sh [输出路径]
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/Zfan.app"
KEXT="$HERE/kext/ECFanPMIO.kext"
ICON="$HERE/assets/AppIcon.icns"

if [ ! -d "$APP" ]; then
  echo "未找到 $APP，请先运行：bash zfan/build.sh" >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo "3.0.0")"
OUT_DMG="${1:-$HERE/Zfan-${VERSION}-macos.dmg}"
VOL_NAME="Zfan ${VERSION}"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/zfan-dmg.XXXXXX")"
TMP_RW_DMG="$(mktemp -u "${TMPDIR:-/tmp}/zfan-rw.XXXXXX").dmg"

cleanup() {
  rm -rf "$STAGE" "$TMP_RW_DMG"
}
trap cleanup EXIT

echo "==> 准备 DMG 内容 ($VOL_NAME) ..."
COPYFILE_DISABLE=1 cp -R "$APP" "$STAGE/Zfan.app"
ln -s /Applications "$STAGE/Applications"

if [ -d "$KEXT" ]; then
  mkdir -p "$STAGE/驱动与脚本"
  COPYFILE_DISABLE=1 cp -R "$KEXT" "$STAGE/驱动与脚本/ECFanPMIO.kext"
  cp "$HERE/setup.sh" "$STAGE/驱动与脚本/setup.sh"
  if [ -d "$HERE/bin" ]; then
    mkdir -p "$STAGE/驱动与脚本/bin"
    cp "$HERE/bin/"* "$STAGE/驱动与脚本/bin/"
  fi
  if [ -f "$HERE/boot/zfan-boot.sh" ]; then
    mkdir -p "$STAGE/驱动与脚本/boot"
    cp "$HERE/boot/zfan-boot.sh" "$STAGE/驱动与脚本/boot/zfan-boot.sh"
  fi
fi

cat > "$STAGE/安装说明.txt" <<'TXT'
Zfan 3.0.0 — HP HyperX OMEN PRO 16 (8F06) 风扇 / 频率 / 功耗墙控制
====================================================================

1. 安装主程序
   将本镜像中的 Zfan.app 拖拽到右侧 Applications（应用程序）文件夹即可。
   首次打开如遇安全提示，请在「系统设置 → 隐私与安全性」中点击「仍要打开」。

2. 内核驱动要求（必需）
   Zfan 依赖 ECFanPMIO.kext 0.2 与主板 EC / AMD CPPC 通信：
   - 将「驱动与脚本/ECFanPMIO.kext」复制到 EFI/OC/Kexts/ 并在 config.plist 中启用后重启；
   - 或直接从仓库根目录运行完整安装脚本：sudo bash zfan/setup.sh

3. 使用与排查
   - 菜单栏默认仅显示 CPU 温度，左键打开 G-Helper 风格面板，右键可快速切换模式。
   - 点击面板底部的「环境自检」可一键核验内核驱动、EC、CPPC、功耗墙与自启状态。
   - 点击「设置 → 日志输出」可开启文件日志（~/Library/Logs/Zfan/zfan.log）或实时查看日志。

开源协议：MIT · 作者：xiaoyizpast
项目仓库：https://github.com/xiaoyizpast/Hackintosh-OMEN-8f06
TXT

# 清理扩展属性与多余隐藏文件
find "$STAGE" -name '._*' -delete 2>/dev/null || true
find "$STAGE" -name '.DS_Store' -delete 2>/dev/null || true

echo "==> 创建可写临时镜像并设置卷图标 ..."
hdiutil create \
  -volname "$VOL_NAME" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDRW \
  -fs HFS+ \
  "$TMP_RW_DMG" >/dev/null

MOUNT_DIR="$(hdiutil attach -readwrite -noverify -noautoopen "$TMP_RW_DMG" | awk -F'\t' '/\/Volumes\//{print $NF; exit}')"
if [ -n "$MOUNT_DIR" ] && [ -d "$MOUNT_DIR" ]; then
  if [ -f "$ICON" ]; then
    cp "$ICON" "$MOUNT_DIR/.VolumeIcon.icns"
    if command -v SetFile >/dev/null 2>&1; then
      SetFile -a C "$MOUNT_DIR" || true
      SetFile -a V "$MOUNT_DIR/.VolumeIcon.icns" || true
    fi
  fi
  sync
  hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force -quiet
fi

echo "==> 压缩为只读 UDZO DMG ..."
rm -f "$OUT_DMG"
hdiutil convert "$TMP_RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT_DMG" >/dev/null

echo "OK -> $OUT_DMG ($(du -h "$OUT_DMG" | awk '{print $1}'))"
shasum -a 256 "$OUT_DMG"
