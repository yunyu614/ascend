# CHANGELOG

## 1.0.0

首个版本。

### 通道
- root 命令、任意文件读写、上传下载（48 KiB 分块）
- 流式输出 `--stream`、后台任务 `--bg` / `--jobs` / `--job` / `--kill`
- 换 uid 执行 `--as`
- token 校验，只监听 `127.0.0.1:47777`
- 守护进程掉线重拉、payload 自动刷新、处理器自检失败回退

### 框架桥
- `bin/ascend-fw.dex`：`app_process` + 纯反射调 binder，绕开 ROM 对 shellCommand 事务的拦截
- 子命令：`probe` `pkg-info` `pkg-list` `pkg-uninstall` `pkg-clear` `pkg-grant`
  `pkg-revoke` `app-start` `app-stop` `app-broadcast` `user-current`
- 设置读写走 `content` 命令：`set get|put|del`

### 体检
- `ascend doctor` 逐项实测，支持 `--json`
- 区分 `fail` 与 `warn`（ROM 限制不算失败）

### 插件
- 输入框上方状态条、Ascend 通道面板、桥日志面板
- 复制诊断胶囊

### 明确不做
- SELinux 域切换：从守护进程派生的 shell 里写 `/proc/self/attr/current` 会让进程
  静默死亡，`su -c` 启动时却正常，环境不可靠，整块移除
