#!/bin/bash
# 把插件装到当前 dsh-go profile（容器里执行，不需要 root）
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
if ! command -v dsh >/dev/null 2>&1; then
  echo "没找到 dsh 命令，请在 dsh-go 的容器里执行" >&2
  exit 1
fi
dsh plugin --profile web add "$HERE"
echo
echo "装好了。界面没变化就去 App 的「引擎」页重启一次引擎。"
