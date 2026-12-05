#!/system/bin/sh
# Keeps the container-side ascend present and current.
# One check at start, then filesystem events (inotifyd) — no polling.
export PATH=/system/bin:/system/xbin:/product/bin
cd / 2>/dev/null
MODDIR=${0%/*}
. "$MODDIR/lib.sh"

HANDLER=/data/local/tmp/ascend-event.sh

write_handler() {
  {
    echo '#!/system/bin/sh'
    echo "MODDIR='$MODDIR'"
    echo '. "$MODDIR/lib.sh"'
    echo 'ensure_client'
    echo 'ensure_bins'
  } > "$HANDLER"
  chmod 755 "$HANDLER"
}

write_handler
log "client watchdog start pid $$ (event driven)"

while :; do
  ROOTFS=$(find_rootfs)
  if [ -z "$ROOTFS" ]; then
    log "rootfs not found yet; retrying in 30s"
    sleep 30
    continue
  fi
  ensure_client
  if [ ! -x /system/bin/inotifyd ]; then
    # 没有 inotifyd 的 ROM：退化成 5 分钟一次检查，别 2 秒空转刷日志
    log "inotifyd 不可用，改为 5 分钟轮询"
    while :; do ensure_client; sleep 300; done
  fi
  BINDIR="$ROOTFS/usr/local/bin"
  mkdir -p "$BINDIR" 2>/dev/null
  # n/d: a file in usr/local/bin was created or deleted
  # D/M: the rootfs directory itself was deleted or moved (runtime replacement)
  /system/bin/inotifyd "$HANDLER" "$BINDIR:nd" "$ROOTFS:DM" 2>>"$LOG"
  log "filesystem watch ended; restarting"
  sleep 2
done
