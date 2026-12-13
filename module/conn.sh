#!/system/bin/sh
# Ascend bridge — handles one connection, runs one command as root.
#
# 协议（第一行之后的全部内容是一条命令）:
#   <命令>                     → 以 root 身份执行（和 v1 完全一样）
#   __FW__ <参数...>            → 走框架桥 ascend-fw.dex（绕开 ROM 挡掉的 cmd 事务）
# 输出后面跟 __RC__<退出码>。
export PATH=/system/bin:/system/xbin:/product/bin:/vendor/bin
cd / 2>/dev/null || cd /data/local/tmp 2>/dev/null

# 与模块其它脚本共用同一套探测逻辑：rootfs 布局换了、包名没配，也能找回 token
MODDIR=${ASCEND_MODDIR:-/data/adb/modules/ascend}
[ -f "$MODDIR/lib.sh" ] && . "$MODDIR/lib.sh"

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
      CLASSPATH=/data/local/tmp/ascend-fw.dex /system/bin/app_process /system/bin AscendFw $args 2>&1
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
