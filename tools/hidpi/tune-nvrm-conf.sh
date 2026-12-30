#!/usr/bin/env bash
# tune-nvrm-conf.sh —— NullMoth 3.4.1 HiDPI / Electron 帧率调优（仅改 /Library/GPUBundles/nvmtl/nvrm610.conf）
# 说明：写入 4 项已验证零花屏表面导入缓存，并锁定 NVMTL_FC_SPEC=0（避免 macOS 26 RenderBox 图标透明 Bug），
#       同时保留原厂 5 行与 NVMTL_NVENCVT=1，自动剔除已知花屏项。
# 原作者：@Game-5040 (MIT License)
# 用法：
#   bash tools/hidpi/tune-nvrm-conf.sh status
#   sudo bash tools/hidpi/tune-nvrm-conf.sh apply
#   sudo bash tools/hidpi/tune-nvrm-conf.sh rollback [--stock]
# 自带时间戳备份、写后读回校验（失败自动回滚）、一键回滚。
set -euo pipefail

CONF="/Library/GPUBundles/nvmtl/nvrm610.conf"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
TARGET_USER="${SUDO_USER:-$(id -un)}"
REAL_HOME="$(dscl . -read "/Users/${TARGET_USER}" NFSHomeDirectory 2>/dev/null | awk '{print $2}' || true)"
[ -n "${REAL_HOME}" ] || REAL_HOME="${HOME}"
BK_ROOT="${REAL_HOME}/EFI-Backups"
TS="$(date +%Y%m%d-%H%M%S)"

need_root() {
  if [ "$(id -u)" != 0 ]; then
    echo "需要 root：sudo bash ${SELF} $*"
    exit 1
  fi
}

status() {
  echo "== 配置: ${CONF}"
  if [ -f "${CONF}" ]; then
    grep -E '^(NVMTL|NVK|NVRM)_' "${CONF}" || true
  else
    echo "（不存在）"
  fi
  echo "== 最近备份"
  ls -dt "${BK_ROOT}"/nvrmconf-* 2>/dev/null | head -3 || echo "（无）"
}

apply() {
  need_root apply
  [ -f "${CONF}" ] || { echo "错误：找不到 ${CONF}"; exit 1; }
  local bk="${BK_ROOT}/nvrmconf-${TS}"
  mkdir -p "${bk}"
  cp -p "${CONF}" "${bk}/nvrm610.conf"
  echo "备份: ${bk}/nvrm610.conf"

  if ! python3 - "${CONF}" <<'PY'
import sys

p = sys.argv[1]
want = {
    "NVMTL_SURF_IMPORT_CACHE": "1",
    "NVMTL_HOST_PAGES_SHARE": "1",
    "NVMTL_SURF_IMPORT_CACHE_MAX_MB": "2048",
    "NVMTL_SURF_IMPORT_CACHE_IDLE_MS": "3600000",
    # 永久锁定 NVMTL_FC_SPEC=0：NVMTL_FC_SPEC=1 在 macOS 26 会污染 .fc1 着色器缓存导致应用图标变全透明
    "NVMTL_FC_SPEC": "0",
}
# 以下参数在 NullMoth 3.4.1 / GB206 上实测导致严重渲染错乱或阻塞，永久禁用：
# - NVK_HUGEPAGE: >=2MB tiled surface 走 2MB 大页会破坏 WindowServer/Chromium 渲染
# - NVMTL_IMAGE_POOL / NVMTL_PRIVATE_POOL: 小纹理池未配 grace 导致瓦片复用冲突 / 同步阻塞
# - NVMTL_TILE_SHADING: 导致 Electron 纹理暴涨闪烁与 Blender 启动崩溃
drop = {
    "NVMTL_ASYNC_COMMIT",
    "NVMTL_IMAGE_POOL",
    "NVMTL_PRIVATE_POOL",
    "NVK_HUGEPAGE",
    "NVRM_EVENT_WAIT",
    "NVMTL_TILE_SHADING",
}

lines = open(p, encoding="utf-8").read().splitlines()
pending = dict(want)
out = []
for l in lines:
    if "=" in l and not l.strip().startswith("#"):
        k = l.split("=", 1)[0].strip()
        if k in drop:
            continue
        if k in pending:
            out.append(f"{k}={pending.pop(k)}")
            continue
    out.append(l)
for k, v in pending.items():
    out.append(f"{k}={v}")

open(p, "w", encoding="utf-8").write("\n".join(out) + "\n")

# 写后立刻读回校验
actual = {}
for l in open(p, encoding="utf-8").read().splitlines():
    s = l.strip()
    if not s or s.startswith("#"):
        continue
    if "=" not in s:
        raise SystemExit(f"校验失败：非法行 {s!r}")
    k, v = s.split("=", 1)
    actual[k.strip()] = v.strip()

for k, v in want.items():
    if actual.get(k) != v:
        raise SystemExit(f"校验失败：{k}={actual.get(k)!r} != {v!r}")
for k in drop:
    if k in actual:
        raise SystemExit(f"校验失败：未移除 {k}")
PY
  then
    echo "✘ 写入或校验失败，自动回滚到 ${bk}/nvrm610.conf"
    cp -p "${bk}/nvrm610.conf" "${CONF}"
    exit 1
  fi

  chown root:wheel "${CONF}"
  chmod 644 "${CONF}"
  echo "✔ 写入并读回校验通过："
  grep -E '^(NVMTL|NVK|NVRM)_' "${CONF}"
  echo
  echo "下一步：重启生效（sudo shutdown -r now）"
  echo "重启后在 HiDPI 下测试全屏切换动画和 Antigravity，并用 tools/hidpi/probe-hidpi.sh 复测。"
  echo "回滚上一版：sudo bash ${SELF} rollback"
  echo "回滚到 3.4.1 原厂默认：sudo bash ${SELF} rollback --stock"
}

rollback() {
  need_root rollback "${2:-}"
  if [ "${2:-}" = "--stock" ]; then
    local bk="${BK_ROOT}/nvrmconf-before-stock-${TS}"
    if [ -f "${CONF}" ]; then
      mkdir -p "${bk}"
      cp -p "${CONF}" "${bk}/nvrm610.conf"
      echo "备份当前配置: ${bk}/nvrm610.conf"
    fi
    local keep_nvenc=0
    if [ -f "${CONF}" ] && grep -Eq '^[[:space:]]*NVMTL_NVENCVT=1[[:space:]]*$' "${CONF}"; then
      keep_nvenc=1
    fi
    cat > "${CONF}" <<'EOF'
NVMTL_VRAM_WS_NONIMAGE_MB=0
NVMTL_VRAM_HEADROOM_MB=256
NVMTL_RES2_WS=1
NVMTL_GSUB_HOSTPTR_LIFT=1
NVMTL_NAK_ARR_SCRATCH=0
EOF
    if [ "${keep_nvenc}" = 1 ]; then
      echo "NVMTL_NVENCVT=1" >> "${CONF}"
    fi
    chown root:wheel "${CONF}"
    chmod 644 "${CONF}"
    echo "✔ 已恢复 NullMoth 3.4.1 标准原厂配置（保留 NVMTL_NVENCVT=${keep_nvenc}）："
    grep -E '^(NVMTL|NVK|NVRM)_' "${CONF}" || true
    echo "重启后生效。"
    return
  fi

  local last
  last="$(ls -dt "${BK_ROOT}"/nvrmconf-* 2>/dev/null | head -1 || true)"
  [ -n "${last}" ] && [ -f "${last}/nvrm610.conf" ] || { echo "错误：没有可用的备份"; exit 1; }
  cp -p "${last}/nvrm610.conf" "${CONF}"
  chown root:wheel "${CONF}"
  chmod 644 "${CONF}"
  echo "✔ 已回滚: ${last}/nvrm610.conf -> ${CONF}"
  grep -E '^(NVMTL|NVK|NVRM)_' "${CONF}" || true
  echo "重启后生效。"
}

case "${1:-status}" in
  apply)    apply ;;
  rollback) rollback "$@" ;;
  status)   status ;;
  *) echo "用法: sudo bash ${SELF} apply|rollback [--stock]|status"; exit 1 ;;
esac
