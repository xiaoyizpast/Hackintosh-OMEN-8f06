#!/usr/bin/env bash
# install.sh — Install / check / uninstall sidecar-fit LaunchAgent daemon
#
# Usage:
#   ./install.sh            build (or use prebuilt bin) + install LaunchAgent
#   ./install.sh status     show daemon status, active displays, and recent log
#   ./install.sh uninstall  stop daemon and remove installed files
#
# No sudo and no reboot required: everything installs under ~/Library/.
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "${SRC_DIR}/.." && pwd)"
ACTION="${1:-install}"

DSH_DIR="${HOME}/Library/DSH"
DST_BIN="${DSH_DIR}/sidecar-fit"
LOG_FILE="${DSH_DIR}/sidecar-fit.log"
BK_DIR="${DSH_DIR}/backup"
LABEL="com.dsh.sidecar-fit"
PLIST="${HOME}/Library/LaunchAgents/${LABEL}.plist"
UID_NUM="$(id -u)"

say()  { printf '%s\n' "$*"; }
ok()   { printf 'OK: %s\n' "$*"; }
die()  { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

build_or_copy() {
  mkdir -p "${DSH_DIR}"
  if command -v swiftc >/dev/null 2>&1; then
    swiftc -O -o "${DST_BIN}" "${SRC_DIR}/sidecar-fit.swift" || die "swiftc build failed"
  elif [ -x "${ROOT_DIR}/bin/sidecar-fit" ]; then
    install -m 755 "${ROOT_DIR}/bin/sidecar-fit" "${DST_BIN}"
  else
    die "neither swiftc nor prebuilt bin/sidecar-fit is available"
  fi
  chmod 755 "${DST_BIN}"
  codesign -f -s - "${DST_BIN}" >/dev/null 2>&1 || true
  "${DST_BIN}" --list >/dev/null 2>&1 || die "binary self-check failed"
}

write_plist() {
  mkdir -p "${HOME}/Library/LaunchAgents"
  cat > "${PLIST}" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>${LABEL}</string>
  <key>ProgramArguments</key><array>
    <string>${DST_BIN}</string>
    <string>--watch</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>StandardOutPath</key><string>${LOG_FILE}</string>
  <key>StandardErrorPath</key><string>${LOG_FILE}</string>
</dict></plist>
PLIST_EOF
  chmod 644 "${PLIST}"
  plutil -lint "${PLIST}" >/dev/null 2>&1 || die "plist validation failed"
}

do_install() {
  local ts bk
  ts="$(date +%Y%m%d-%H%M%S)"
  bk="${BK_DIR}/${ts}-sidecar-fit"
  mkdir -p "${bk}"
  [ -f "${DST_BIN}" ] && cp -p "${DST_BIN}" "${bk}/sidecar-fit.before"
  [ -f "${PLIST}" ] && cp -p "${PLIST}" "${bk}/sidecar-fit.plist.before"

  build_or_copy
  write_plist

  launchctl bootout "gui/${UID_NUM}/${LABEL}" >/dev/null 2>&1 || true
  launchctl bootstrap "gui/${UID_NUM}" "${PLIST}" || die "launchctl bootstrap failed"
  launchctl kickstart -k "gui/${UID_NUM}/${LABEL}" >/dev/null 2>&1 || true
  sleep 1

  local pid
  pid="$(pgrep -f -- "${DST_BIN} --watch" | head -1 || true)"
  [ -n "${pid}" ] || die "sidecar-fit daemon did not stay running; check ${LOG_FILE}"
  ok "installed and running (PID=${pid}, backup=${bk})"
  say "Check status: ${0} status"
  say "Watch log:    tail -n 20 ${LOG_FILE}"
}

do_status() {
  local pid
  pid="$(pgrep -f -- "${DST_BIN} --watch" 2>/dev/null | head -1 || true)"
  if [ -n "${pid}" ]; then
    say "daemon: running (PID=${pid})"
  else
    say "daemon: not running"
  fi
  if [ -x "${DST_BIN}" ]; then
    "${DST_BIN}" --list 2>/dev/null || true
  fi
  if [ -f "${LOG_FILE}" ]; then
    say "--- recent log ---"
    tail -n 10 "${LOG_FILE}"
  fi
}

do_uninstall() {
  launchctl bootout "gui/${UID_NUM}/${LABEL}" >/dev/null 2>&1 || true
  rm -f "${PLIST}" "${DST_BIN}" /tmp/com.dsh.sidecar-fit.watch.pid
  ok "uninstalled ${LABEL}"
}

case "${ACTION}" in
  install)   do_install ;;
  status)    do_status ;;
  uninstall) do_uninstall ;;
  *)         die "usage: ${0} [install|status|uninstall]" ;;
esac
