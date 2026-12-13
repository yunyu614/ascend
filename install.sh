#!/system/bin/sh
# 装 / 升级 Ascend（需要 root）
#   su -c 'sh install.sh'                从本目录的 module/ 安装
#   su -c 'sh install.sh /path/to/module' 从指定目录安装
set -e
HERE=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
if [ -n "$1" ]; then
  SRC=$1
elif [ -f "$HERE/module/module.prop" ]; then
  SRC="$HERE/module"
elif [ -f "$HERE/module.prop" ]; then
  SRC="$HERE"
else
  echo "找不到模块文件，请把 zip 解压后从模块目录执行，或传入路径" >&2
  exit 1
fi

M=/data/adb/modules/ascend

echo "== 源目录 $SRC =="
mkdir -p "$M/bin"
for f in module.prop lib.sh conn.sh conn.legacy.sh bridge.sh service.sh \
         client-watch.sh uninstall.sh customize.sh action.sh ascend; do
  [ -f "$SRC/$f" ] && cp -f "$SRC/$f" "$M/$f"
done
for f in ascend-fw.dex; do
  [ -f "$SRC/bin/$f" ] && cp -f "$SRC/bin/$f" "$M/bin/$f"
done
[ -f "$M/config.sh" ] || { [ -f "$SRC/config.example.sh" ] && cp -f "$SRC/config.example.sh" "$M/config.sh"; }

chmod 755 "$M"/*.sh "$M/ascend" 2>/dev/null
chmod 644 "$M/lib.sh" "$M/module.prop" "$M/config.sh" "$M/bin/ascend-fw.dex" 2>/dev/null

echo "== 铺运行文件 =="
cp -f "$M/bin/ascend-fw.dex" /data/local/tmp/ascend-fw.dex
chmod 644 /data/local/tmp/ascend-fw.dex

echo "== 铺容器客户端 =="
MODDIR="$M"
. "$M/lib.sh"
ROOTFS=$(find_rootfs)
if [ -n "$ROOTFS" ]; then
  cp -f "$M/ascend" "$ROOTFS/usr/local/bin/ascend" && chmod 755 "$ROOTFS/usr/local/bin/ascend"
  echo "  -> $ROOTFS/usr/local/bin/ascend"
else
  echo "  还没找到容器 rootfs，先跳过；client-watch 起来后会自己补上" >&2
fi

echo "== 重启守护 =="
pkill -f 'ascend/[b]ridge.sh' 2>/dev/null || true
pkill -f 'ascend/[c]lient-watch.sh' 2>/dev/null || true
sleep 1
setsid /system/bin/sh "$M/bridge.sh" </dev/null >/dev/null 2>&1 &
setsid /system/bin/sh "$M/client-watch.sh" </dev/null >/dev/null 2>&1 &
sleep 2
echo "== 完成，回容器里跑：ascend doctor =="
