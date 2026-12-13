#!/system/bin/sh
# Ascend bridge — handles one connection, runs one command as root.
#
# 协议（第一行之后的全部内容是一条命令）:
#   <命令>                     → 以 root 身份执行（和 v1 完全一样）
#   __FW__ <参数...>            → 走框架桥 ascend-fw.dex（绕开 ROM 挡掉的 cmd 事务）
# 输出后面跟 __RC__<退出码>。
export PATH=/system/bin:/system/xbin:/product/bin:/vendor/bin
cd / 2>/dev/null || cd /data/local/tmp 2>/dev/null

# 这条路径是每次连接的热路径，自带一份探测逻辑，不 source 外部文件：
# 少一个依赖，就少一种「上一个文件没铺好导致通道全断」的可能。
find_token() {
  if [ -n "${DSH_TOKEN_FILE:-}" ]; then echo "$DSH_TOKEN_FILE"; return; fi
  if [ -f /data/adb/modules/ascend/config.sh ]; then
    . /data/adb/modules/ascend/config.sh 2>/dev/null
  fi
  if [ -n "${APP_PACKAGE:-}" ]; then
    for base in /data/user/0 /data/data; do
      for sub in files/runtime/rootfs files/ubuntu/rootfs files/proot/rootfs files/rootfs; do
        f="$base/$APP_PACKAGE/$sub/root/.ascend/token"
        if [ -s "$f" ]; then echo "$f"; return; fi
      done
    done
  fi
  # 没配包名就自动探测：已知布局 + 任意 */*/rootfs
  for f in /data/user/0/*/files/runtime/rootfs/root/.ascend/token \
           /data/data/*/files/runtime/rootfs/root/.ascend/token \
           /data/user/0/*/files/*/rootfs/root/.ascend/token \
           /data/data/*/files/*/rootfs/root/.ascend/token; do
    if [ -s "$f" ]; then echo "$f"; return; fi
  done
}

TOKEN_FILE=$(find_token)

IFS= read -r token || exit 1
expected=$(cat "$TOKEN_FILE" 2>/dev/null)
if [ -z "$expected" ] || [ "$token" != "$expected" ]; then
  echo "AUTH_FAIL"
  exit 1
fi

line=""
IFS= read -r line || :   # EOF 时 read 仍会赋值，别覆盖它
rest=$(cat)
rc=1

case "$line" in
  __FW__*)
    args=${line#__FW__}
    [ -n "$rest" ] && args="$args $rest"
    if [ ! -s /data/local/tmp/ascend-fw.dex ]; then
      echo "框架桥没装（/data/local/tmp/ascend-fw.dex 缺失），重新启用模块或重启手机"
      rc=127
    else
      # 参数由客户端用单引号包好，这里按 shell 规则还原成数组再原样传进去，
      # 否则 `am broadcast "a b"` 这种带空格的参数会被切碎
      eval "set -- $args"
      CLASSPATH=/data/local/tmp/ascend-fw.dex /system/bin/app_process /system/bin AscendFw "$@" 2>&1
      rc=$?
    fi
    ;;
  *)
    if [ -z "$line" ] && [ -z "$rest" ]; then
      rc=0
    else
      if [ -n "$rest" ]; then cmd="$line
$rest"; else cmd="$line"; fi
      /system/bin/sh -c "$cmd" 2>&1
      rc=$?
    fi
    ;;
esac

echo "__RC__$rc"
