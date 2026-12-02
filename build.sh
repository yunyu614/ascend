#!/bin/bash
# 在容器里重建框架桥 dex 与模块目录（需要 javac + r8.jar）
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
R8=/root/workspace/omnix/tools/r8.jar
cd "$ROOT"
mkdir -p build/classes build/dex
javac --release 8 -d build/classes src/AscendFw.java
java -cp "$R8" com.android.tools.r8.D8 --min-api 21 --output build/dex build/classes/AscendFw.class
cp build/dex/classes.dex module/bin/ascend-fw.dex
chmod 755 module/*.sh
cp client/ascend module/ascend
echo "构建完成：module/bin/ascend-fw.dex"
