#!/system/bin/sh
# Root bridge supervisor: runs the listener in the foreground and restarts it
# when it exits. While the bridge is healthy this process sleeps in wait(),
# so there is no periodic wake-up.
export PATH=/system/bin:/system/xbin:/product/bin
cd / 2>/dev/null
MODDIR=${0%/*}
. "$MODDIR/lib.sh"

PORT=${DSH_ROOT_PORT:-47777}
PAYLOAD=/data/local/tmp/ascend-conn.sh

ensure_payload() {
  if [ ! -s "$PAYLOAD" ] || ! same "$PAYLOAD" "$MODDIR/conn.sh"; then
    cp "$MODDIR/conn.sh" "$PAYLOAD" 2>>"$LOG" && chmod 755 "$PAYLOAD" && log "payload refreshed"
  fi
}

ensure_payload
ensure_bins
log "bridge supervisor start pid $$ (port $PORT)"

# 自检：本地连一次，确认处理器能跑通；不通过就回退到 v1.6 的处理器
self_test() {
  tok=$(cat "$(find_token)" 2>/dev/null)
  [ -n "$tok" ] || return 0
  out=$(printf '%s\n%s\n' "$tok" "echo READY" | /system/bin/busybox nc -w 3 127.0.0.1 "$PORT" 2>/dev/null)
  case "$out" in *READY*__RC__0*) return 0 ;; esac
  return 1
}

while :; do
  /system/bin/sh -c "exec /system/bin/toybox nc -L -s 127.0.0.1 -p $PORT /system/bin/sh $PAYLOAD" 2>>"$LOG"
  rc=$?
  log "bridge exited rc=$rc"
  sleep 1
  if ! pgrep -f "nc -L -s 127.0.0.1 -p $PORT" >/dev/null 2>&1 && self_test; then
    log "self-test ok"
  elif [ -s "$MODDIR/conn.legacy.sh" ]; then
    cp -f "$MODDIR/conn.legacy.sh" "$PAYLOAD" 2>/dev/null && chmod 755 "$PAYLOAD" && log "self-test failed -> legacy payload"
  fi
  if pgrep -f "nc -L -s 127.0.0.1 -p $PORT" >/dev/null 2>&1; then
    log "another listener is alive; supervisor exiting"
    exit 0
  fi
  sleep 2
done
