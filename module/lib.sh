#!/system/bin/sh
# Shared helpers for the ascend module. Sourced, not executed.
# Caller must set MODDIR (module directory) before sourcing.

LOG=${DSH_ROOT_LOG:-/data/local/tmp/ascend.log}
CLIENT=usr/local/bin/ascend
BINS="ascend-fw.dex"

log() {
  echo "[$(date '+%m-%d %H:%M:%S')] $*" >> "$LOG"
  n=$(wc -l < "$LOG" 2>/dev/null)
  if [ -n "$n" ] && [ "$n" -gt 400 ]; then
    tail -n 200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
  fi
}

# 容器的 rootfs 在哪儿。
# dsh-go 换过目录布局（runtime / ubuntu / proot / 直接 files/rootfs），
# 这里按顺序都试一遍，最后用 token 的路径反推——只要容器里跑过 ascend，
# 就一定能找回来，不用用户手写 config.sh。
ROOTFS_SUBS="files/runtime/rootfs files/ubuntu/rootfs files/proot/rootfs files/rootfs"

find_rootfs() {
  if [ -n "${DSH_ROOT_ROOTFS:-}" ]; then echo "$DSH_ROOT_ROOTFS"; return; fi
  if [ -f "$MODDIR/config.sh" ]; then . "$MODDIR/config.sh" 2>/dev/null; fi
  if [ -n "$_ROOTFS_CACHE" ] && [ -d "$_ROOTFS_CACHE/usr/local/bin" ]; then
    echo "$_ROOTFS_CACHE"; return
  fi
  if [ -n "${APP_PACKAGE:-}" ]; then
    for base in /data/user/0 /data/data; do
      for sub in $ROOTFS_SUBS; do
        d="$base/$APP_PACKAGE/$sub"
        if [ -d "$d/usr/local/bin" ]; then _ROOTFS_CACHE="$d"; echo "$d"; return; fi
      done
    done
  fi
  # 没配包名就自动探测：先认已知布局
  for base in /data/user/0 /data/data; do
    for sub in $ROOTFS_SUBS; do
      for d in "$base"/*/"$sub"; do
        if [ -d "$d/usr/local/bin" ]; then _ROOTFS_CACHE="$d"; echo "$d"; return; fi
      done
    done
  done
  # 仍找不到：按容器里的 token 反推 rootfs 根目录
  for f in /data/user/0/*/files/*/rootfs/root/.ascend/token \
           /data/data/*/files/*/rootfs/root/.ascend/token; do
    if [ -s "$f" ]; then d=${f%/root/.ascend/token}; _ROOTFS_CACHE="$d"; echo "$d"; return; fi
  done
}

find_token() {
  if [ -n "${DSH_TOKEN_FILE:-}" ]; then echo "$DSH_TOKEN_FILE"; return; fi
  if [ -f "$MODDIR/config.sh" ]; then . "$MODDIR/config.sh" 2>/dev/null; fi
  if [ -n "${_TOKEN_CACHE:-}" ] && [ -s "$_TOKEN_CACHE" ]; then echo "$_TOKEN_CACHE"; return; fi
  if [ -n "${APP_PACKAGE:-}" ]; then
    for base in /data/user/0 /data/data; do
      for sub in $ROOTFS_SUBS; do
        f="$base/$APP_PACKAGE/$sub/root/.ascend/token"
        if [ -s "$f" ]; then _TOKEN_CACHE="$f"; echo "$f"; return; fi
      done
    done
  fi
  for f in /data/user/0/*/files/*/rootfs/root/.ascend/token \
           /data/data/*/files/*/rootfs/root/.ascend/token; do
    if [ -s "$f" ]; then _TOKEN_CACHE="$f"; echo "$f"; return; fi
  done
}

same() {
  a=$(md5sum "$1" 2>/dev/null | cut -d' ' -f1)
  b=$(md5sum "$2" 2>/dev/null | cut -d' ' -f1)
  [ -n "$a" ] && [ "$a" = "$b" ]
}

# Root-side helpers (SELinux switcher + framework bridge) live in /data/local/tmp
# so the connection handler can exec them without touching the module path.
ensure_bins() {
  ok=0
  for f in $BINS; do
    src="$MODDIR/bin/$f"
    dst="/data/local/tmp/$f"
    [ -s "$src" ] || { log "missing $src"; ok=1; continue; }
    if [ ! -s "$dst" ] || ! same "$src" "$dst"; then
      if cp -f "$src" "$dst" 2>>"$LOG"; then
        chmod 755 "$dst" 2>>"$LOG"
        log "installed $dst"
      else
        log "install FAILED $dst"
        ok=1
      fi
    fi
  done
  return $ok
}

# Copy the container-side client when it is missing or not the module's version.
ensure_client() {
  ROOTFS=$(find_rootfs)
  if [ -z "$ROOTFS" ]; then
    log "container rootfs not found; client not checked"
    return 1
  fi
  T="$ROOTFS/$CLIENT"
  if [ ! -s "$T" ] || ! same "$T" "$MODDIR/ascend"; then
    mkdir -p "$ROOTFS/usr/local/bin" 2>/dev/null
    if cp "$MODDIR/ascend" "$T" 2>/dev/null && chmod 755 "$T" 2>/dev/null; then
      log "client installed ($T)"
      return 0
    fi
    log "client install FAILED ($T)"
    return 1
  fi
  return 0
}

# 端口是否在监听：读 /proc/net/tcp*，不依赖 busybox / nc。
# 精简 ROM 上没有 /system/bin/busybox，用 nc 探测会把「在听」报成「没起来」。
port_listening() {
  hex=$(printf '%04X' "${1:-47777}" 2>/dev/null) || return 1
  awk -v h=":$hex" '$4 == "0A" { split($2, a, ":"); if (":" a[2] == h) { f = 1 } }
                     END { exit !f }' /proc/net/tcp /proc/net/tcp6 2>/dev/null
}
