#!/bin/bash
# 构建两个可选工具：smcread（命令行读 SMC）与 GPUTempBar.app（菜单栏温度）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "==> smcread"
clang -O2 -o "$HERE/smcread" "$HERE/smcread.c" -framework IOKit -framework CoreFoundation

echo "==> GPUTempBar.app"
APP="$HERE/GPUTempBar.app"
mkdir -p "$APP/Contents/MacOS"
cp "$HERE/GPUTempBar-Info.plist" "$APP/Contents/Info.plist"
clang -O2 -fobjc-arc -o "$APP/Contents/MacOS/GPUTempBar" "$HERE/GPUTempBar.m" \
      -framework Cocoa -framework IOKit

echo "完成："
echo "  $HERE/smcread"
echo "  $APP"
