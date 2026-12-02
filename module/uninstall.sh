#!/system/bin/sh
# Runs when the module is removed: stop helpers and delete generated files.
DATA_DIR=/data/local/tmp

pkill -f 'ascend/[w]atch.sh' 2>/dev/null
pkill -f 'ascend/[b]ridge.sh' 2>/dev/null
pkill -f 'ascend/[c]lient-watch.sh' 2>/dev/null
pkill -f 'ascend-event.sh' 2>/dev/null
pkill -f ascend-conn.sh 2>/dev/null

rm -f "$DATA_DIR/ascend-conn.sh"
rm -f "$DATA_DIR/ascend.log"
rm -f "$DATA_DIR/ascend-event.sh"
rm -f "$DATA_DIR/dshsh"
rm -f "$DATA_DIR/ascend-fw.dex"

for base in /data/user/0 /data/data; do
  f="$base/io.github.ccch1mneyyy.dsh_app/files/runtime/rootfs/usr/local/bin/ascend"
  [ -f "$f" ] && rm -f "$f"
done

echo "ascend: removed"
