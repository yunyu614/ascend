#!/system/bin/sh
# Root bridge supervisor: runs the listener in the foreground and restarts it
# when it exits. While the bridge is healthy this process sleeps in wait(),
# so there is no periodic wake-up.
export PATH=/system/bin:/system/xbin:/product/bin
cd / 2>/dev/null
MODDIR=${0%/*}
. "$MODDIR/lib.sh"

PORT=${DSH_ROOT_PORT:-}
if [ -z "$PORT" ]; then
  [ -f "$MODDIR/config.sh" ] && . "$MODDIR/config.sh" 2>/dev/null
  PORT=${PORT:-47777}
fi
PAYLOAD=/data/local/tmp/ascend-conn.sh

ensure_payload() {
  if [ ! -s "$PAYLOAD" ] || ! same "$PAYLOAD" "$MODDIR/conn.sh"; then
    cp "$MODDIR/conn.sh" "$PAYLOAD" 2>>"$LOG" && chmod 755 "$PAYLOAD" && log "payload refreshed"
  fi
}

ensure_payload
ensure_bins

# 端口已有 listener 时不要再 bind：之前会反复 "nc: bind: Address already in use"
# 然后 supervisor 退出、service.sh 再拉起，日志里刷一堆失败。这里直接驻留等它。
if port_listening "$PORT"; then
  log "port $PORT already served; supervisor idles (pid $$)"
  while :; do sleep 300; done
fi

log "bridge supervisor start pid $$ (port $PORT)"


while :; do
  /system/bin/sh -c "exec /system/bin/toybox nc -L -s 127.0.0.1 -p $PORT /system/bin/sh $PAYLOAD" 2>>"$LOG"
  rc=$?
  log "bridge exited rc=$rc"
  sleep 1
  if pgrep -f "nc -L -s 127.0.0.1 -p $PORT" >/dev/null 2>&1; then
    log "another listener is alive; supervisor exiting"
    exit 0
  fi
  sleep 2
done
