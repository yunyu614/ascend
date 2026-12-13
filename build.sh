#!/bin/bash
# 在容器里重建框架桥 dex 与模块目录（需要 javac + r8.jar）
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

# 版本只有一个来源：module.prop；client 里的 VERSION 必须跟它一致
VER_MODULE=$(grep '^version=' module/module.prop | cut -d= -f2)
VER_CLIENT=$(sed -n 's/^VERSION = "\(.*\)"$/\1/p' client/ascend | head -1)
if [ -n "$VER_CLIENT" ] && [ "$VER_MODULE" != "$VER_CLIENT" ]; then
  echo "版本不一致：module/module.prop=$VER_MODULE，client/ascend VERSION=$VER_CLIENT" >&2
  exit 1
fi

# r8.jar：可用 R8 环境变量指定，否则在常见位置找
R8=${R8:-}
if [ -z "$R8" ]; then
  for c in "$HOME/tools/r8.jar" ./tools/r8.jar /usr/share/r8/r8.jar \
           /tmp/omnix-toolchain/r8.jar /opt/omnix-toolchain/r8.jar /opt/r8/r8.jar; do
    [ -f "$c" ] && R8="$c" && break
  done
fi
[ -n "$R8" ] && [ -f "$R8" ] || { echo "找不到 r8.jar，请用 R8=/path/to/r8.jar ./build.sh" >&2; exit 1; }

mkdir -p build/classes build/dex
rm -rf build/classes build/dex
mkdir -p build/classes build/dex

# JDK 8 没有 --release，退回到 -source/-target
if javac --release 8 -d build/classes src/AscendFw.java 2>/dev/null; then
  :
else
  echo "javac 不支持 --release，改用 -source 8 -target 8"
  javac -source 8 -target 8 -d build/classes src/AscendFw.java
fi

java -cp "$R8" com.android.tools.r8.D8 --min-api 21 --output build/dex \
  $(find build/classes -name '*.class')

cp build/dex/classes.dex module/bin/ascend-fw.dex
chmod 755 module/*.sh
cp client/ascend module/ascend
chmod 755 module/ascend
echo "构建完成：module/bin/ascend-fw.dex（v$VER_MODULE）"
