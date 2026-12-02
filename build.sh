#!/bin/bash
# 在容器里重建框架桥 dex 与模块目录（需要 javac + r8.jar）
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
# r8.jar：可用 R8 环境变量指定，否则在常见位置找
R8=${R8:-}
if [ -z "$R8" ]; then
  for c in /root/workspace/omnix/tools/r8.jar "$HOME/tools/r8.jar" ./tools/r8.jar; do
    [ -f "$c" ] && R8="$c" && break
  done
fi
[ -n "$R8" ] && [ -f "$R8" ] || { echo "找不到 r8.jar，请用 R8=/path/to/r8.jar ./build.sh" >&2; exit 1; }
cd "$ROOT"
mkdir -p build/classes build/dex
javac --release 8 -d build/classes src/AscendFw.java
java -cp "$R8" com.android.tools.r8.D8 --min-api 21 --output build/dex build/classes/AscendFw.class
cp build/dex/classes.dex module/bin/ascend-fw.dex
chmod 755 module/*.sh
cp client/ascend module/ascend
echo "构建完成：module/bin/ascend-fw.dex"
