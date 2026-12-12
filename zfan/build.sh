#!/bin/bash
# 在 macOS 上编译 ECFanPMIO.kext (0.2) 与 Zfan.app (3.1.1)（无需 Xcode 工程）
# 用法：bash zfan/build.sh [--dmg]
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
CXX="$(xcrun --find clang++)"
SWIFTC="$(xcrun --find swiftc)"
KERN="$SDK/System/Library/Frameworks/Kernel.framework/Headers"
IOKIT="$SDK/System/Library/Frameworks/IOKit.framework/Headers"

echo "SDK    : $SDK"
echo "CXX    : $CXX"
echo "SWIFTC : $SWIFTC"

# 1. 编译 ECFanPMIO.kext
echo
echo "==> [1/2] 编译 ECFanPMIO.kext ..."
KDIR="$HERE/kext"
rm -rf "$KDIR/build" "$KDIR/ECFanPMIO.kext"
mkdir -p "$KDIR/build" "$KDIR/ECFanPMIO.kext/Contents/MacOS"

CFLAGS=(
  -arch x86_64
  -mkernel
  -fapple-kext
  -fno-rtti
  -fno-exceptions
  -fno-common
  -nostdinc++
  -Os
  -I"$KERN"
  -I"$IOKIT"
  -I"$SDK/usr/include"
  -D__KERNEL__
  -DKERNEL
)

"$CXX" "${CFLAGS[@]}" -c "$KDIR/ECFanPMIO.cpp" -o "$KDIR/build/ECFanPMIO.o"

LIBS=()
if [ -f "$SDK/usr/lib/libkmod.a" ]; then
  LIBS+=(-lkmod)
fi
if [ -f "$SDK/usr/lib/libcc_kext.a" ]; then
  LIBS+=(-lcc_kext)
fi

"$CXX" -arch x86_64 -mkernel -nostdlib -Wl,-kext -Wl,-all_load \
  "$KDIR/build/ECFanPMIO.o" \
  -o "$KDIR/ECFanPMIO.kext/Contents/MacOS/ECFanPMIO" \
  -L"$SDK/usr/lib" "${LIBS[@]}"

cp "$KDIR/Info.plist" "$KDIR/ECFanPMIO.kext/Contents/Info.plist"
plutil -lint "$KDIR/ECFanPMIO.kext/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$KDIR/ECFanPMIO.kext"
rm -rf "$KDIR/build"
echo "OK -> $KDIR/ECFanPMIO.kext"
file "$KDIR/ECFanPMIO.kext/Contents/MacOS/ECFanPMIO" || true
kextutil -n "$KDIR/ECFanPMIO.kext" 2>&1 || echo "(kextutil 告警在 OpenCore 注入时通常可忽略)"

# 2. 编译 Zfan.app (3.1.1, SwiftUI + G-Helper 风格)
echo
echo "==> [2/2] 编译 Zfan.app (3.1.1) ..."
APP="$HERE/Zfan.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

"$SWIFTC" -O -sdk "$SDK" -target x86_64-apple-macosx13.0 \
  "$HERE/src/ZfanLogger.swift" \
  "$HERE/src/NVRMTelemetry.swift" \
  "$HERE/src/HardwareBridge.swift" \
  "$HERE/src/ZfanStore.swift" \
  "$HERE/src/ZfanViews.swift" \
  "$HERE/src/main.swift" \
  -framework SwiftUI -framework Cocoa -framework IOKit \
  -o "$APP/Contents/MacOS/FanControl"

if [ -f "$HERE/assets/AppIcon.icns" ]; then
  cp "$HERE/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>CFBundleExecutable</key><string>FanControl</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>com.local.zfan</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Zfan</string>
  <key>CFBundleDisplayName</key><string>Zfan</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>3.1.1</string>
  <key>CFBundleVersion</key><string>311</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP"
echo "OK -> $APP"

if [ "${1:-}" = "--dmg" ]; then
  echo
  echo "==> [3/3] 打包 DMG 安装镜像 ..."
  bash "$HERE/package-dmg.sh"
fi

echo
echo "编译完成！下一步运行："
echo "  sudo bash \"$HERE/setup.sh\"        # 完整安装 kext + App + CLI + 开机守护"
echo "  bash \"$HERE/package-dmg.sh\"       # 单独打包 Zfan-3.1.1-macos.dmg"
echo "重启后验证："
echo "  sysctl kern.cppc kern.ecpl kern.ecfan"
echo "  fan profile office"
