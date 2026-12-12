#!/bin/bash
# HP OMEN 16 (8F06) 统一驱动拉取入口（封装 fetch-kexts.py）
# 用法：
#   ./fetch-kexts.sh                           # 默认拉取 full 全量驱动至 boards/8F06/EFI/OC/Kexts
#   ./fetch-kexts.sh --profile minimal         # 仅拉取装机最小集
#   ./fetch-kexts.sh --mirror https://gh-proxy.com/  # 使用国内镜像加速
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$HERE/fetch-kexts.py" "$@"
