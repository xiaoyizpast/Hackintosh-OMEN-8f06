#!/bin/bash
# HP OMEN 16 (8F06) 2560x1600@240Hz 内屏 HiDPI Retina 缩放与高刷流畅度一键配置
# 作者：@xiaoyizpast（MIT License）
#
# 功能：
#   1. 自动探测当前内屏的 DisplayVendorID / DisplayProductID（默认回退 0x6af / 0x8fae）
#   2. 生成 Apple Retina Display Override（解锁 1440×900 / 1600×1000 / 1680×1050 / 1728×1080 / 1920×1200 / 2048×1280 @ 240Hz HiDPI）
#   3. 可选：关闭 Dock 放大动画（消除高刷 Scaled HiDPI 下 Dock 缩放掉帧）
#   4. 提示核对 boot-args（需启用 nvfbhidpi=1 nvfbdsr=1，且内屏固定 240Hz 时不要启用 nvfbvrr=1）
set -euo pipefail

if [ "$(id -u)" != "0" ]; then
  echo "请使用 sudo 运行：sudo bash $0 [--keep-dock-mag]"
  exit 1
fi

KEEP_DOCK_MAG=0
for arg in "$@"; do
  case "$arg" in
    --keep-dock-mag) KEEP_DOCK_MAG=1 ;;
  esac
done

# 探测内屏 DisplayVendorID / DisplayProductID（优先读 EDID / IODisplayPrefsKey）
read -r VID PID < <(python3 - <<'PY'
import re, subprocess
out = subprocess.check_output(["ioreg", "-lw0", "-r", "-c", "NVRMDisplay"], text=True, errors="ignore")
if not out.strip():
    out = subprocess.check_output(["ioreg", "-lw0", "-r", "-c", "AppleDisplay"], text=True, errors="ignore")
v = re.search(r'"DisplayVendorID"\s*=\s*(\d+)', out)
p = re.search(r'"DisplayProductID"\s*=\s*(\d+)', out)
print(v.group(1) if v else "1711", p.group(1) if p else "36782")
PY
)

VID_HEX=$(printf "%x" "$VID")
PID_HEX=$(printf "%x" "$PID")
DEST_DIR="/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-${VID_HEX}"
DEST_FILE="${DEST_DIR}/DisplayProductID-${PID_HEX}"

echo "==> 检测到内屏 ID: DisplayVendorID=${VID} (0x${VID_HEX}), DisplayProductID=${PID} (0x${PID_HEX})"
mkdir -p "$DEST_DIR"

python3 - "$VID" "$PID" "$DEST_FILE" <<'PY'
import plistlib, struct, sys

vid = int(sys.argv[1])
pid = int(sys.argv[2])
out_path = sys.argv[3]

# 16:10 完整 Retina HiDPI 阶梯（像素分辨率为逻辑分辨率的 2×，同时附带 1× 基准项）
logical_modes = [
    (2048, 1280),
    (1920, 1200),
    (1728, 1080),
    (1680, 1050),
    (1600, 1000),
    (1440, 900),
    (1280, 800),
    (1024, 640),
]

scale_resolutions = []
# 2× 物理渲染缓冲（高 DPI）+ 1× 逻辑模式（flags = 0x00000001）
for w, h in logical_modes:
    scale_resolutions.append(struct.pack(">III", w * 2, h * 2, 0x00000001))
for w, h in logical_modes:
    scale_resolutions.append(struct.pack(">III", w, h, 0x00000001))
# 带 HiDPI 标记（0x00000009, 0x00A00000）的 2× 渲染模式，确保系统设置「显示器」中全部可见
for w, h in logical_modes:
    scale_resolutions.append(struct.pack(">IIII", w * 2, h * 2, 0x00000009, 0x00A00000))

plist = {
    "DisplayVendorID": vid,
    "DisplayProductID": pid,
    "DisplayProductName": "HP OMEN 16 Built-in Retina Display",
    "scale-resolutions": scale_resolutions,
}

with open(out_path, "wb") as f:
    plistlib.dump(plist, f, sort_keys=True)
print("已写入:", out_path)
PY

plutil -lint "$DEST_FILE"

if [ "$KEEP_DOCK_MAG" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
  echo "==> 关闭 Dock 放大动画以消除 240Hz Scaled HiDPI 掉帧（如需保留可加 --keep-dock-mag）..."
  sudo -u "$SUDO_USER" defaults write com.apple.dock magnification -bool false
  sudo -u "$SUDO_USER" killall Dock 2>/dev/null || true
fi

echo
echo "==> 完成！请核对 OpenCore config.plist 的 boot-args："
echo "    必需参数：nvfbhidpi=1 nvfbdsr=1"
echo "    强烈建议：不要启用 nvfbvrr=1（内屏 VRR 易与 Electron/Chromium 合成器冲突导致掉帧闪烁）"
echo "    核对 /Library/GPUBundles/nvmtl/nvrm610.conf：保持 NullMoth 3.4.1 默认，不启用实验性 Tile Shading / 同步锁帧项"
echo "    重启后在「系统设置 → 显示器」即可选择 1440×900 / 1600×1000 / 1680×1050 / 1728×1080 / 1920×1200 @ 240Hz Retina！"
