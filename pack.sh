#!/bin/bash
# 打包成可刷入的模块 zip：dist/ascend-<版本>.zip
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
VER=$(grep '^version=' module/module.prop | cut -d= -f2)
NAME=$(grep '^id=' module/module.prop | cut -d= -f2)

rm -rf build/ziproot
mkdir -p build/ziproot/META-INF/com/google/android
cp -a module/. build/ziproot/
rm -f build/ziproot/config.sh
cp -a zip-templates/META-INF/. build/ziproot/META-INF/ 2>/dev/null || true
chmod 755 build/ziproot/*.sh build/ziproot/META-INF/com/google/android/update-binary
chmod 644 build/ziproot/lib.sh build/ziproot/bin/ascend-fw.dex build/ziproot/module.prop

mkdir -p dist
OUT="dist/${NAME}-v${VER}.zip"
rm -f "$OUT"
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

# 插件包
PVER=$(node -p "require('./plugin/local-ascend/package.json').version")
POUT="dist/local-ascend-v${PVER}.zip"
rm -f "$POUT"
python3 - "$ROOT/plugin/local-ascend" "$POUT" <<'PYZ'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(src):
        dirs[:] = [d for d in dirs if d != 'node_modules']
        for f in sorted(files):
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, os.path.dirname(src)))
PYZ
echo "已生成 $POUT"
