#!/system/bin/sh
# KernelSU 模块页的「操作 / Action」按钮：一键把桥拉起来（不用重启手机）
export PATH=/system/bin:/system/xbin:/product/bin
cd / 2>/dev/null
MODDIR=${0%/*}
. "$MODDIR/lib.sh"

echo "== Ascend =="
ensure_bins
echo "框架桥: $( [ -s /data/local/tmp/ascend-fw.dex ] && echo 就位 || echo 缺失 )"

if pgrep -f 'ascend/[b]ridge.sh' >/dev/null 2>&1; then
  echo "桥已在跑"
else
  setsid /system/bin/sh "$MODDIR/bridge.sh" </dev/null >/dev/null 2>&1 &
  echo "已启动桥 pid $!"
fi
if ! pgrep -f 'ascend/[c]lient-watch.sh' >/dev/null 2>&1; then
  setsid /system/bin/sh "$MODDIR/client-watch.sh" </dev/null >/dev/null 2>&1 &
  echo "已启动客户端守护"
fi
sleep 2
PORT=${DSH_ROOT_PORT:-}
if [ -z "$PORT" ]; then
  [ -f "$MODDIR/config.sh" ] && . "$MODDIR/config.sh" 2>/dev/null
  PORT=${PORT:-47777}
fi
if port_listening "$PORT"; then
  echo "端口 $PORT: 在听"
else
  echo "端口 $PORT: 没起来，看 $LOG"
fi
tail -5 "$LOG" 2>/dev/null
