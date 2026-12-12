#!/bin/bash
# GPUTemp：安装 / 查看 / 卸载（一次 sudo、一次重启）
# 用法：sudo ./install.sh install|status|rollback
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
WS="$(cd "$HERE/../.." && pwd)"
ESP=/Volumes/SYSTEM
CFG="$ESP/EFI/OC/config.plist"
KEXT="$HERE/GPUTemp.kext"
DST="$ESP/EFI/OC/Kexts/GPUTemp.kext"
NAME=GPUTemp
PY=/usr/bin/python3
say() { printf '%s\n' "$*"; }
die() { printf '错误：%s\n' "$*" >&2; exit 1; }
need_root() { [ "$(id -u)" = 0 ] || die "需要 root：sudo bash $0 $*"; }

mount_esp() {
    [ -f "$CFG" ] && return 0
    say "挂载 ESP…"
    diskutil mount disk0s1 >/dev/null 2>&1 || diskutil repairVolume disk0s1 >/dev/null 2>&1
    diskutil mount disk0s1 >/dev/null 2>&1 || diskutil mount readOnly disk0s1 >/dev/null 2>&1
    [ -f "$CFG" ] || die "ESP 挂载失败：先跑 sudo diskutil repairVolume disk0s1 再重试"
}

disable_probe() {
    "$PY" - "$CFG" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, 'rb') as f: d = plistlib.load(f)
add = d['Kernel']['Add']
old = [e for e in add if e.get('BundlePath') == 'GPUTempProbe.kext']
if not old:
    print('旧探针条目：无')
    sys.exit(0)
add[:] = [e for e in add if e.get('BundlePath') != 'GPUTempProbe.kext']
with open(path, 'wb') as f: plistlib.dump(d, f, sort_keys=False)
print('旧探针条目：已移除 %d 条' % len(old))
PY
    if [ -d "$ESP/EFI/OC/Kexts/GPUTempProbe.kext" ]; then
        mv "$ESP/EFI/OC/Kexts/GPUTempProbe.kext" "$ESP/EFI/OC/Kexts/GPUTempProbe.kext.removed-$(date +%Y%m%d-%H%M%S)"
    fi
}

plist_add() {
    "$PY" - "$CFG" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, 'rb') as f: d = plistlib.load(f)
add = d['Kernel']['Add']
add[:] = [e for e in add if e.get('BundlePath') != 'GPUTemp.kext']
entry = {
    'Arch': 'x86_64', 'BundlePath': 'GPUTemp.kext',
    'Comment': 'GPU temp via Blackwell THERM 0xAD0A90..A4 + VirtualSMC', 'Enabled': True,
    'ExecutablePath': 'Contents/MacOS/GPUTemp', 'MaxKernel': '',
    'MinKernel': '25.0.0', 'PlistPath': 'Contents/Info.plist',
}
add.append(entry)
with open(path, 'wb') as f: plistlib.dump(d, f, sort_keys=False)
print('Kernel.Add：%d 条（GPUTemp 在最后）' % len(add))
PY
}

plist_del() {
    "$PY" - "$CFG" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, 'rb') as f: d = plistlib.load(f)
add = d['Kernel']['Add']
n = len(add)
add[:] = [e for e in add if e.get('BundlePath') != 'GPUTemp.kext']
with open(path, 'wb') as f: plistlib.dump(d, f, sort_keys=False)
print('Kernel.Add：%d → %d 条' % (n, len(add)))
PY
}

check_deps() {
    [ -d "$ESP/EFI/OC/Kexts/VirtualSMC.kext" ] || die "ESP 上没有 VirtualSMC.kext；先确认 OpenCore 能加载 VirtualSMC"
    "$PY" - "$CFG" <<'PY' || die "VirtualSMC 没有启用到 Kernel.Add，GPUTemp 会因依赖缺失而不加载"
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
ok = [e for e in d['Kernel']['Add'] if e.get('BundlePath') == 'VirtualSMC.kext' and e.get('Enabled')]
sys.exit(0 if ok else 1)
PY
}

check() {
    plutil -lint "$CFG" >/dev/null || die "config.plist 校验失败"
    local got want
    got=$(stat -f %z "$DST/Contents/MacOS/$NAME" 2>/dev/null || echo 0)
    want=$(stat -f %z "$KEXT/Contents/MacOS/$NAME")
    [ "$got" = "$want" ] || die "复制不完整（${got} != ${want}）"
    say "ESP 上二进制：$got 字节，校验一致"
    [ -f "$DST/Contents/Info.plist" ] || die "Info.plist 未复制"
    if command -v ocvalidate >/dev/null 2>&1; then
        ocvalidate "$CFG" 2>&1 | tail -2 | sed 's/^/  ocvalidate: /'
    fi
}

do_install() {
    need_root install
    mount_esp
    check_deps
    [ -x "$KEXT/Contents/MacOS/$NAME" ] || die "没有编译好的 ${KEXT}，先跑 ./build.sh"
    local ts; ts=$(date +%Y%m%d-%H%M%S)
    cp "$CFG" "$CFG.bak-gputemp-${ts}" || die "备份 config 失败"
    rm -rf "$DST"; mkdir -p "$DST/Contents/MacOS"
    cp "$KEXT/Contents/Info.plist" "$DST/Contents/" || die "复制 plist 失败"
    cp "$KEXT/Contents/MacOS/$NAME" "$DST/Contents/MacOS/" || die "复制二进制失败"
    disable_probe
    plist_add
    check
    say ""
    say "已安装。重启后运行："
    say "  ./install.sh status"
    say "回滚：sudo ./install.sh rollback"
}

do_rollback() {
    need_root rollback
    mount_esp
    local ts; ts=$(date +%Y%m%d-%H%M%S)
    cp "$CFG" "$CFG.bak-gputemp-rm-${ts}" || die "备份 config 失败"
    plist_del
    plutil -lint "$CFG" >/dev/null || die "config.plist 校验失败"
    mv "$DST" "$HERE/GPUTemp.kext.removed-${ts}" 2>/dev/null || true
    say "已移除条目与 kext。重启后生效。"
}

do_status() {
    if [ ! -f "$CFG" ]; then
        say "ESP 未挂载（status 不挂载；需要时 sudo bash $0 install）"
    fi
    say "== 已加载 =="
    kmutil showloaded 2>/dev/null | awk '/GPUTemp/{print "  "$6, $7}' || true
    say "== 驱动属性 =="
    ioreg -rc GPUTemp -w0 2>/dev/null | grep -E '"(Version|BarLen|BarPhys|Error|ValidMask|HeaderMask|RangeMask|TempS[1-6]|TempMax|Temperature|RawS[1-6])"' | sed 's/^ *//' | head -22
    say "== SMC 键 =="
    if [ -x "$HERE/tools/smcread" ]; then
        "$HERE/tools/smcread" TG0D TG0P 2>&1 | sed 's/^/  /'
    else
        say "  （可选）clang -O2 -o tools/smcread tools/smcread.c -framework IOKit -framework CoreFoundation"
    fi
    say "== NVAccel 自带温度（应该仍然没有）=="
    local t; t=$(ioreg -rc NVAccel -l 2>/dev/null | grep -o '"Temperature(C)"=[0-9]*' | head -1)
    [ -n "$t" ] && say "  $t" || say "  仍无 Temperature(C)"
}

case "${1:-status}" in
    install)  do_install ;;
    rollback) do_rollback ;;
    status)   do_status ;;
    "")       do_status ;;
    *)        die "用法：sudo bash $0 install|status|rollback" ;;
esac
