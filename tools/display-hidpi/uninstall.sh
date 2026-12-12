#!/bin/bash
# 卸载 HP OMEN 16 (8F06) 内屏 Display Override
set -euo pipefail

if [ "$(id -u)" != "0" ]; then
  echo "请使用 sudo 运行：sudo bash $0"
  exit 1
fi

read -r VID PID < <(python3 - <<'PY'
import re, subprocess
out = subprocess.check_output(["ioreg", "-lw0", "-r", "-c", "NVRMDisplay"], text=True, errors="ignore")
v = re.search(r'"DisplayVendorID"\s*=\s*(\d+)', out)
p = re.search(r'"DisplayProductID"\s*=\s*(\d+)', out)
print(v.group(1) if v else "1711", p.group(1) if p else "36782")
PY
)

VID_HEX=$(printf "%x" "$VID")
PID_HEX=$(printf "%x" "$PID")
TARGET="/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-${VID_HEX}/DisplayProductID-${PID_HEX}"

if [ -f "$TARGET" ]; then
  rm -f "$TARGET"
  rmdir "$(dirname "$TARGET")" 2>/dev/null || true
  echo "已删除: $TARGET（重启后生效）"
else
  echo "未找到 Override 文件: $TARGET"
fi
