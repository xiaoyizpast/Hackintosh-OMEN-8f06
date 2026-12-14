#!/bin/bash
# install.sh — install / remove the Continuity Camera capability shim
#
#   ./install.sh            install (build + LaunchAgent + self-healing guard)
#   ./install.sh status     show current state
#   ./install.sh uninstall  remove everything (keeps camera apps untouched)
#
# No sudo needed: everything lives in ~ (dylib, guard script, LaunchAgent) and
# uses launchctl setenv, which applies to processes launched afterwards.

set -u

SRC="$(cd "$(dirname "$0")" && pwd)"
DSH="$HOME/Library/DSH"
DYLIB="$DSH/caps.dylib"
GUARD="$DSH/camera-caps-guard.sh"
PLIST="$HOME/Library/LaunchAgents/com.dsh.camera-caps.plist"
LABEL="com.dsh.camera-caps"

log() { printf '%s\n' "$*"; }

need_clang() {
    if ! /usr/bin/xcrun --find clang >/dev/null 2>&1; then
        log "FAIL: 需要 Xcode Command Line Tools（xcode-select --install）"
        exit 1
    fi
}

build() {
    need_clang
    /bin/mkdir -p "$DSH"
    /usr/bin/xcrun clang -dynamiclib -fobjc-arc -framework Foundation -framework Metal \
        -o "$DYLIB" "$SRC/caps.m" || { log "FAIL: 编译 caps.m 失败"; exit 1; }
    /bin/chmod 644 "$DYLIB"
    /usr/bin/codesign --force --sign - "$DYLIB" 2>/dev/null || true
    log "dylib: $DYLIB ($(/usr/bin/stat -f%z "$DYLIB") B)"
}

install_guard() {
    /bin/cp "$SRC/camera-caps-guard.sh" "$GUARD" || { log "FAIL: 复制守卫脚本失败"; exit 1; }
    /bin/chmod 755 "$GUARD"
    /bin/mkdir -p "$HOME/Library/LaunchAgents"
    /usr/bin/sed "s#__GUARD__#$GUARD#g" "$SRC/com.dsh.camera-caps.plist" > "$PLIST"
    /usr/bin/plutil -lint "$PLIST" >/dev/null || { log "FAIL: plist 不合法"; exit 1; }
    log "guard: $GUARD"
    log "agent: $PLIST"
}

activate() {
    /bin/launchctl bootout "gui/$(/usr/bin/id -u)/$LABEL" 2>/dev/null
    /bin/launchctl setenv DYLD_INSERT_LIBRARIES "$DYLIB"
    /bin/launchctl bootstrap "gui/$(/usr/bin/id -u)" "$PLIST" 2>/dev/null
    /usr/bin/killall ContinuityCaptureAgent 2>/dev/null
    /usr/bin/killall avconferenced 2>/dev/null
    /bin/sleep 2
    log "已安装：登录时注入，每 20 秒自愈。"
}

status() {
    log "== 状态 =="
    if [ -f "$DYLIB" ]; then
        log "dylib: 存在 $(/usr/bin/stat -f%z "$DYLIB") B  $(/sbin/md5 -q "$DYLIB" 2>/dev/null || /usr/bin/shasum -a 256 "$DYLIB" | /usr/bin/cut -d" " -f1)"
    else
        log "dylib: 不存在"
    fi
    log "env:   $(/bin/launchctl getenv DYLD_INSERT_LIBRARIES 2>/dev/null || true)"
    if /bin/launchctl list | /usr/bin/grep -q -- "$LABEL"; then
        log "agent: 已加载 ($LABEL)"
    else
        log "agent: 未加载"
    fi
    for name in ContinuityCaptureAgent avconferenced; do
        pid=$(/usr/bin/pgrep -x -- "$name" 2>/dev/null | head -1)
        if [ -n "$pid" ]; then
            n=$(/usr/sbin/lsof -p "$pid" 2>/dev/null | /usr/bin/grep -c -- "caps.dylib" || true)
            log "$name: pid=$pid caps=$n"
        else
            log "$name: 未运行"
        fi
    done
    log "日志: ~/Library/DSH/camera-caps.log（只有自愈杀掉进程时才写）"
}

uninstall() {
    /bin/launchctl bootout "gui/$(/usr/bin/id -u)/$LABEL" 2>/dev/null
    /bin/launchctl unsetenv DYLD_INSERT_LIBRARIES 2>/dev/null
    /bin/rm -f "$PLIST" "$GUARD" "$DYLIB"
    /usr/bin/killall ContinuityCaptureAgent 2>/dev/null
    /usr/bin/killall avconferenced 2>/dev/null
    log "已卸载。相机恢复到未打补丁前的行为。"
}

case "${1:-install}" in
    install)   build; install_guard; activate; status ;;
    status)    status ;;
    uninstall) uninstall ;;
    *)         log "用法: $0 [install|status|uninstall]"; exit 2 ;;
esac
