#!/system/bin/sh
# 装/升级 Ascend（需要 root）。用法：su -c 'sh install.sh'
set -e
SRC=${1:-/sdcard/Download/dshmod.new}
M=/data/adb/modules/ascend
R=/data/user/0/io.github.ccch1mneyyy.dsh_app/files/runtime/rootfs

echo "== 安装到 $M =="
mkdir -p "$M/bin"
for f in module.prop lib.sh conn.sh conn.legacy.sh bridge.sh service.sh client-watch.sh uninstall.sh customize.sh action.sh ascend; do
  [ -f "$SRC/$f" ] && cp -f "$SRC/$f" "$M/$f"
done
for f in dshsh ascend-fw.dex; do
  [ -f "$SRC/bin/$f" ] && cp -f "$SRC/bin/$f" "$M/bin/$f"
done
chmod 755 "$M"/*.sh "$M/ascend" "$M/bin/dshsh" 2>/dev/null
chmod 644 "$M/lib.sh" "$M/module.prop" "$M/bin/ascend-fw.dex" 2>/dev/null

echo "== 铺运行文件 =="
cp -f "$M/bin/dshsh" /data/local/tmp/dshsh && chmod 755 /data/local/tmp/dshsh
cp -f "$M/bin/ascend-fw.dex" /data/local/tmp/ascend-fw.dex && chmod 644 /data/local/tmp/ascend-fw.dex

echo "== 铺容器客户端 =="
mkdir -p "$R/usr/local/bin"
cp -f "$M/ascend" "$R/usr/local/bin/ascend"
chmod 755 "$R/usr/local/bin/ascend"

echo "== 重启桥 =="
pkill -f 'ascend/[b]ridge.sh' 2>/dev/null || true
pkill -f 'ascend/[c]lient-watch.sh' 2>/dev/null || true
sleep 1
setsid /system/bin/sh "$M/bridge.sh" </dev/null >/dev/null 2>&1 &
setsid /system/bin/sh "$M/client-watch.sh" </dev/null >/dev/null 2>&1 &
sleep 2
echo "== 完成，回容器里跑：ascend doctor =="
