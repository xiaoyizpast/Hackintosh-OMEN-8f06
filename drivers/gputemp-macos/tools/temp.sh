#!/bin/bash
# 打印 GPU 温度：TG0D = edge，TG0P = hotspot
# 用法：./temp.sh        一次
#       ./temp.sh -w     每 2 秒刷新（Ctrl-C 退出）
HERE="$(cd "$(dirname "$0")" && pwd)"
READ="$HERE/smcread"
[ -x "$READ" ] || { echo "缺少 smcread，先编译：clang -O2 -o $READ $HERE/smcread.c -framework IOKit -framework CoreFoundation"; exit 1; }
val() { "$READ" "$1" 2>/dev/null | sed -nE 's/.*=> *([0-9.]+) °C.*/\1/p'; }
if [ "${1:-}" = "-w" ]; then
  while :; do
    printf '\redge %s °C   hotspot %s °C   %s   ' "$(val TG0D)" "$(val TG0P)" "$(date +%H:%M:%S)"
    sleep 2
  done
else
  printf 'edge(TG0D) %s °C   hotspot(TG0P) %s °C   %s\n' "$(val TG0D)" "$(val TG0P)" "$(date +%H:%M:%S)"
fi
