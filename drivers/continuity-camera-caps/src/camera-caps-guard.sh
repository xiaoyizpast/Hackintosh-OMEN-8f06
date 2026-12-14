#!/bin/bash
# camera-caps-guard.sh — keep ContinuityCaptureAgent and avconferenced loaded with caps.dylib
#
# Installed by install.sh to ~/Library/DSH/camera-caps-guard.sh and driven by
# ~/Library/LaunchAgents/com.dsh.camera-caps.plist (RunAtLoad + StartInterval 20 s).
#
# Why two processes:
#   - ContinuityCaptureAgent does the Continuity Camera negotiation and owns the
#     CMIO provider (QuickTime, Photo Booth, most apps).
#   - avconferenced does AVConference capture for FaceTime calls; if it started
#     before DYLD_INSERT_LIBRARIES was set it has no shim and FaceTime shows
#     "no video" while the iPhone never lights up.
# Killing a process that lacks the shim makes launchd respawn it with the
# current launchctl environment (which includes DYLD_INSERT_LIBRARIES).

set -u

DYLIB="$HOME/Library/DSH/caps.dylib"
LOG="$HOME/Library/DSH/camera-caps.log"

[ -f "$DYLIB" ] || exit 0

/bin/launchctl setenv DYLD_INSERT_LIBRARIES "$DYLIB"

for name in ContinuityCaptureAgent avconferenced; do
    pid=$(/usr/bin/pgrep -x -- "$name" 2>/dev/null | head -1)
    [ -n "$pid" ] || continue
    if ! /usr/sbin/lsof -p "$pid" 2>/dev/null | /usr/bin/grep -q -- "caps.dylib"; then
        echo "$(date '+%F %T') kill $name $pid (no caps)" >> "$LOG"
        /usr/bin/killall "$name" 2>/dev/null
    fi
done

exit 0
