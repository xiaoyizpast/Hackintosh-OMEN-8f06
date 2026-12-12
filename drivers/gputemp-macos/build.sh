#!/bin/bash
# 构建 GPUTemp.kext（只读 GPU 温度 + 通过 VirtualSMC 发布 SMC 键）
#
# 依赖：
#   1. MacKernelSDK（内核头文件 + libkmod 源码）
#        https://github.com/acidanthera/MacKernelSDK
#      用 MKS 环境变量指定路径，或放在以下任一位置：
#        ./MacKernelSDK, ../MacKernelSDK, ~/MacKernelSDK
#   2. Xcode 或 Command Line Tools（clang / ld / plutil）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

find_mks() {
    if [ -n "${MKS:-}" ]; then echo "$MKS"; return; fi
    for c in "$HERE/MacKernelSDK" "$HERE/../MacKernelSDK" "$HOME/MacKernelSDK"; do
        [ -d "$c/Headers" ] && { echo "$c"; return; }
    done
}
MKS="$(find_mks || true)"
if [ -z "$MKS" ] || [ ! -d "$MKS/Headers" ]; then
    cat >&2 <<'EOF'
错误：找不到 MacKernelSDK。

  git clone --depth 1 https://github.com/acidanthera/MacKernelSDK.git
  export MKS="$PWD/MacKernelSDK"        # 或放到本目录下

MacKernelSDK 提供内核头文件与 libkmod 的 c_start/c_stop 蹦床（Apple 的 kext 工具链
在 Xcode 26 里已移除，这一步无法用系统 SDK 代替）。
EOF
    exit 1
fi

KDIR="$MKS/Headers"
KMOD="$MKS/Library/kmod"
OUT="$HERE/build"; rm -rf "$OUT"; mkdir -p "$OUT"
mkdir -p "$HERE/GPUTemp.kext/Contents/MacOS"

FLAGS=(-std=c++14 -fapple-kext -DKERNEL -D__KERNEL__ -fno-rtti -fno-exceptions
       -fno-threadsafe-statics -O2 -w -target x86_64-apple-macos11.0
       -DPRODUCT_NAME=GPUTemp -DMODULE_VERSION=1.0.0
       -nostdinc -isystem "$KDIR" -I"$HERE/vendor" -I"$HERE/src")

echo "==> 编译 GPUTemp.cpp"
clang++ "${FLAGS[@]}" -c "$HERE/src/GPUTemp.cpp" -o "$OUT/GPUTemp.o"

echo "==> 编译 km_info.c（必须是 C 编译器，否则 _kmod_info.start 为 0）"
clang -x c -std=gnu11 -fapple-kext -DKERNEL -D__KERNEL__ -O2 -w \
      -target x86_64-apple-macos11.0 -nostdinc -isystem "$KDIR" \
      -c "$HERE/src/km_info.c" -o "$OUT/km_info.o"

echo "==> 编译 libkmod 蹦床"
clang -x c -std=gnu11 -O2 -w -target x86_64-apple-macos11.0 \
      -nostdinc -isystem "$KDIR" -c "$KMOD/c_start.c" -o "$OUT/c_start.o"
clang -x c -std=gnu11 -O2 -w -target x86_64-apple-macos11.0 \
      -nostdinc -isystem "$KDIR" -c "$KMOD/c_stop.c" -o "$OUT/c_stop.o"

echo "==> 链接"
cp "$HERE/Info.plist" "$HERE/GPUTemp.kext/Contents/Info.plist"
ld -arch x86_64 -kext -o "$HERE/GPUTemp.kext/Contents/MacOS/GPUTemp" \
   "$OUT/GPUTemp.o" "$OUT/km_info.o" "$OUT/c_start.o" "$OUT/c_stop.o"

plutil -lint "$HERE/Info.plist" >/dev/null || { echo "Info.plist 语法错误"; exit 1; }

# 自检：_kmod_info 与 __start 都必须存在
if ! nm -m "$HERE/GPUTemp.kext/Contents/MacOS/GPUTemp" | grep -q "(__DATA,__data) external _kmod_info"; then
    echo "自检失败：缺少 _kmod_info"; exit 1
fi
if ! nm -m "$HERE/GPUTemp.kext/Contents/MacOS/GPUTemp" | grep -q "__start"; then
    echo "自检失败：缺少 __start（c_start.o 没链上）"; exit 1
fi

echo "构建完成：$(stat -f %z "$HERE/GPUTemp.kext/Contents/MacOS/GPUTemp") 字节"
