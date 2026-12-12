#!/bin/bash
# HP OMEN 16 (8F06) · Macos setup tool 启动入口（直接双击即可打开原生图形界面 App）
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/Macos setup tool.app"

if [ ! -d "$APP" ] && command -v swiftc >/dev/null 2>&1; then
  echo "==> 首次运行：正在编译 Macos setup tool.app ..."
  bash "$DIR/build-app.sh"
fi

if [ -d "$APP" ]; then
  open "$APP"
  exit 0
fi

exec bash "$DIR/omen-8f06-assistant.sh"
