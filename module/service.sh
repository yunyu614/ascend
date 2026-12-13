#!/system/bin/sh
# Ascend — module service entry (KernelSU late_start).
# Starts three helpers; none of them polls while things are healthy:
#   bridge.sh        keeps the root command listener up (restarts on exit)
#   client-watch.sh  restores the container client on startup + filesystem events
export PATH=/system/bin:/system/xbin:/product/bin
cd / 2>/dev/null
MODDIR=${0%/*}
. "$MODDIR/lib.sh"

VER=$(grep '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
log "boot start (v${VER:-?})"

pkill -f 'ascend/[w]atch.sh' 2>/dev/null
pkill -f 'ascend/[b]ridge.sh' 2>/dev/null
pkill -f 'ascend/[c]lient-watch.sh' 2>/dev/null
pkill -f ascend-conn.sh 2>/dev/null
sleep 1

ensure_bins
log "bins ready rc=$?"

setsid /system/bin/sh "$MODDIR/bridge.sh" </dev/null >/dev/null 2>&1 &
log "bridge supervisor pid $!"

setsid /system/bin/sh "$MODDIR/client-watch.sh" </dev/null >/dev/null 2>&1 &
log "client watchdog pid $!"
