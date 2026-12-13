#!/bin/bash
# 打包成可刷入的模块 zip 和插件 tgz：dist/ascend-v<版本>.zip、dist/local-ascend-<版本>.tgz
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

VER=$(grep '^version=' module/module.prop | cut -d= -f2)
NAME=$(grep '^id=' module/module.prop | cut -d= -f2)
PLUGIN_VER=$(node -p "require('./plugin/local-ascend/package.json').version")
if [ "$VER" != "$PLUGIN_VER" ]; then
  echo "版本不一致：module.prop=$VER，插件=$PLUGIN_VER" >&2
  exit 1
fi

rm -rf build/ziproot
mkdir -p build/ziproot/META-INF/com/google/android
cp -a module/. build/ziproot/
rm -f build/ziproot/config.sh
cp -a zip-templates/META-INF/. build/ziproot/META-INF/ 2>/dev/null || true
chmod 755 build/ziproot/*.sh build/ziproot/META-INF/com/google/android/update-binary
chmod 644 build/ziproot/lib.sh build/ziproot/bin/ascend-fw.dex build/ziproot/module.prop

mkdir -p dist
OUT="dist/${NAME}-v${VER}.zip"
rm -f "$OUT" "$OUT.sha256"
python3 - "$ROOT/build/ziproot" "$OUT" <<'PYZ'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(src):
        for f in sorted(files):
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, src))
PYZ
echo "已生成 $OUT"
sha256sum "$OUT" | tee "$OUT.sha256"

# 插件包：用 npm pack 出 .tgz（App 手动导入只认这种）
# 只覆盖本次要出的版本，历史版本的 tgz 保留下来
rm -f "dist/local-ascend-${PLUGIN_VER}.tgz" "dist/local-ascend-${PLUGIN_VER}.tgz.sha256"
( cd plugin/local-ascend && npm pack --silent --pack-destination "$ROOT/dist" >/dev/null )
TGZ="dist/local-ascend-${PLUGIN_VER}.tgz"
echo "已生成 $TGZ"
sha256sum "$TGZ" | tee "$TGZ.sha256"
