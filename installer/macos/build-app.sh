#!/bin/bash
# 编译原生 macOS SwiftUI 图形化避坑部署与多系统管理应用：Macos setup tool.app (v2.2.0)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
SWIFTC="$(xcrun --find swiftc)"
APP="$HERE/Macos setup tool.app"

echo "==> 编译 Macos setup tool.app (v2.2.0, SwiftUI, x86_64)..."
rm -rf "$APP" "$HERE/OMEN 8F06 Setup.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

"$SWIFTC" -O -parse-as-library -sdk "$SDK" -target x86_64-apple-macosx13.0 \
  "$HERE/app/SetupApp.swift" \
  -framework SwiftUI -framework AppKit -framework Foundation \
  -o "$APP/Contents/MacOS/MacosSetupTool"

if [ -f "$HERE/app/AppIcon.icns" ]; then
  cp "$HERE/app/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>MacosSetupTool</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>com.omen8f06.macossetuptool</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Macos setup tool</string>
  <key>CFBundleDisplayName</key><string>Macos setup tool</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>2.2.0</string>
  <key>CFBundleVersion</key><string>220</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP"
echo "OK -> $APP"
ls -lh "$APP/Contents/MacOS/MacosSetupTool"
