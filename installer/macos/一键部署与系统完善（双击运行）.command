#!/bin/bash
# HP OMEN 16 (8F06) · macOS 图形化避坑部署与系统完善入口（直接双击即可打开原生 App）
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/OMEN 8F06 Setup.app"

# 若本机未预编译且安装了 Command Line Tools，自动快速编译原生 SwiftUI App
if [ ! -d "$APP" ] && command -v swiftc >/dev/null 2>&1; then
  echo "==> 首次运行：正在编译原生图形界面 OMEN 8F06 Setup.app ..."
  bash "$DIR/build-app.sh"
fi

if [ -d "$APP" ]; then
  open "$APP"
  exit 0
fi

# 兜底：若系统既无预编译 App 又未装 Command Line Tools，自动退回原生弹窗向导
exec bash "$DIR/omen-8f06-assistant.sh"
