#!/system/bin/sh
# KernelSU/Magisk 安装时执行
SKIPMOUNT=true
PROPFILE=false
POSTFSDATA=false
LATESTARTSERVICE=true

VER=$(grep '^version=' "$MODPATH/module.prop" 2>/dev/null | cut -d= -f2)
ui_print "- Ascend v${VER:-?}"
ui_print "- root 命令 + 框架桥 + SELinux 域切换"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/conn.sh" 0 0 0755 2>/dev/null
set_perm "$MODPATH/bridge.sh" 0 0 0755 2>/dev/null
set_perm "$MODPATH/service.sh" 0 0 0755 2>/dev/null
set_perm "$MODPATH/client-watch.sh" 0 0 0755 2>/dev/null
set_perm "$MODPATH/uninstall.sh" 0 0 0755 2>/dev/null
set_perm "$MODPATH/lib.sh" 0 0 0644 2>/dev/null
set_perm "$MODPATH/ascend" 0 0 0755 2>/dev/null
