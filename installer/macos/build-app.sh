#!/bin/bash
# 编译原生 macOS SwiftUI 图形化避坑部署与完善应用：OMEN 8F06 Setup.app（无需 Xcode 工程）
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
SWIFTC="$(xcrun --find swiftc)"
APP="$HERE/OMEN 8F06 Setup.app"

echo "==> 编译 OMEN 8F06 Setup.app (SwiftUI, x86_64)..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

"$SWIFTC" -O -parse-as-library -sdk "$SDK" -target x86_64-apple-macosx13.0 \
  "$HERE/app/SetupApp.swift" \
  -framework SwiftUI -framework AppKit -framework Foundation \
  -o "$APP/Contents/MacOS/OMENSetup"

# 复用 Zfan 自定义图标作为默认图标（如有）
if [ -f "$HERE/../../zfan/assets/AppIcon.icns" ]; then
  cp "$HERE/../../zfan/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>CFBundleExecutable</key><string>OMENSetup</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>com.omen8f06.setup</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>OMEN 8F06 Setup</string>
  <key>CFBundleDisplayName</key><string>OMEN 8F06 避坑助手</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>2.1.0</string>
  <key>CFBundleVersion</key><string>210</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP"
echo "OK -> $APP"
ls -lh "$APP/Contents/MacOS/OMENSetup"
