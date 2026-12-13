# CHANGELOG

## 1.0.5

处理 ROM 裁掉 `shellCommand` 之后 pm / am 全废的问题。

### 模块 / 框架桥

- `AscendFw` 增加 pm / am 兼容层，把常用子命令翻译成具体 binder 调用：
  `pm list packages|path|uninstall|clear|grant|revoke|enable|disable|dump`、
  `am start|force-stop|kill|broadcast|stack|task-kill`，
  另有独立子命令 `pkg-path`、`pkg-enable` / `pkg-disable`、`task-list`、`task-kill`、`app-kill`。
- `conn.sh` 的 `__FW__` 路由改成先 `eval set --` 再 `"$@"` 传参，
  带空格的参数（例如 `am broadcast "a b"`）不再被切碎。
- `conn.sh` 回到自带 token 探测、不 source 外部脚本：热路径上少一个依赖，
  就少一种「别处没铺好导致通道全断」的可能。

### 客户端

- 新增 `ascend pm ...` 与 `ascend am ...`：先走框架桥，桥不认这条子命令时再退回系统二进制，
  原始报错照常透出。
- `doctor` 的 pm / am 项改成按内容判定。管道末端的 `head` 退出码恒为 0，拿 rc 判断会误判成可用；
  本 ROM 没有 `shellCommand` 时如实说明「已由 ascend pm / ascend am 接管」，不再报故障。

### 实测

HyperOS 4 / Android 17：`pm`、`am` 均报 `Failed transaction (2147483646)`；
`ascend pm list packages`、`ascend pm path <包>`、`ascend am stack` 正常；
`ascend doctor` 10/10 通过。

## 1.0.4

适配 DSH Go 0.3（`dsh 0.3.0-rc.1`），顺手把通道探测和构建收口。

### 插件

- `engines.dsh` 扩成 `>=0.2.1-rc.2 <0.3.0-0 || >=0.3.0-alpha.1 <0.4.0-0`。
  之前只声明 0.2 区间，引擎升到 0.3 后插件被判为不兼容，profile 启动直接拒绝挂载，
  即使代码其实完全能用。
- 通道状态改看 `ascend --status --json` 的结构化结果，中文文案只作兜底。
  以前靠 `out.includes('桥正常')`，客户端文案一改或输出被本地化就误报「通道断开」。
- 状态条加了重入保护：上一轮 `--status` 没回来时不再叠加新的进程。
- 面板数据取数失败时给一行说明，不再让面板卡在空状态。
- 面板新增 `chat.panel` 位置（聊天页输入框上方的插件胶囊）。老版本 App 忽略该位置。
- `doctor --json` 的解析能容忍被日志污染的输出；体检超时从 50s 收到 45s。

### 客户端

- 新增 `ascend --status --json`，输出 `{"ok":true,"port":47777}` 或
  `{"ok":false,"error":"桥没在跑|token 不匹配|握手未完成"}`，退出码仍为 0 / 111。
- 新增 `ascend --version`。
- `--status` 自己处理连接错误，`--json` 模式下不再吐中文多行提示。
- `--job <id> <行数>` 的行数收口到 1–2000，避免一条命令把整个日志倒进终端。

### 模块

- **rootfs 探测适配新布局**：除 `files/runtime/rootfs`，再认 `files/ubuntu/rootfs`、
  `files/proot/rootfs`、`files/rootfs`；都找不到时按容器里的 token 路径反推。
  DSH Go 换过容器目录，旧逻辑只认一种布局，换过之后客户端就不会被铺进容器。
- 探测结果做缓存，`client-watch.sh` 每轮不再重新扫一遍全部应用目录；
  目录被替换（inotify `D/M`）后缓存自然失效。
- `conn.sh` 改为复用 `lib.sh` 的 `find_token`，不再维护第二份路径逻辑。
- `install.sh` 用同一个 `find_rootfs`，不再写死 `runtime` 路径。
- 版本号只在 `module.prop` 维护：`customize.sh` 的 `ui_print` 和 `service.sh` 的启动日志
  都改成现读，不再手抄（之前启动日志还写着 `v2.1`）。
- `build.sh`：JDK 8 没有 `--release` 时回退 `-source 8 -target 8`；
  R8 多了几个搜索位置；构建前校验 `module.prop` 与客户端 `VERSION` 一致。
- `pack.sh`：打包前校验模块与插件版本一致，补上 tgz 的 sha256。

## 1.0.3

模块与插件统一版本号 1.0.3。

### 模块

- 端口探测改读 `/proc/net/tcp`，不再依赖 `/system/bin/busybox`。
  精简 ROM 上没有 busybox 时，「操作」页会把正在监听的端口报成「没起来」。
- 支持 `/data/adb/modules/ascend/config.sh` 里的 `PORT`，与早前文档一致；
  `DSH_ROOT_PORT` 仍然优先。
- 没有 `inotifyd` 的系统不再每 2 秒空转刷日志，退化为 5 分钟一次检查。

### 客户端

- `--status` 真正校验 token：以前只验证 TCP 能连上，token 不匹配也会显示「桥正常」。
  现在失败会区分「桥没在跑」「token 不匹配」「握手未完成」。
- 端口文件内容损坏时不再抛 Python 栈。

### 插件

- 体检、复制诊断改用延后效果（`pending` + `result`）。以前在点按里同步跑
  `--status` + 设备信息 + `doctor --json`，实测 3.2 秒以上，超过 App 的点按响应上限，
  表现为「未响应」。
- 客户端路径每次现查，不再在插件加载时定死。模块在插件之后才铺客户端时，
  以前会一直显示「容器里没有 ascend」。
- 面板「重新体检」立刻返回，由面板数据重取；「复制诊断」用最近一次结果。
- 容器里没有 `/data` 时，磁盘一行退回根分区，不再整行消失。

## 1.0.1

稳定性修复。

### 修复
- **AscendFw probe 崩溃**：`app_process` 跑 probe 时会给主线程 prepare Looper，把 HwUI 渲染线程带起来，
  进程退出阶段踩到已销毁的 mutex（`HandleUsingDestroyedMutex` / `libhwui CommonWorkerThread`）。
  现在 probe 不走 Looper，其余命令结束后 `quitSafely` 再 `System.exit`，退出路径不再依赖 JVM 收尾。
- **端口占用导致 supervisor 反复重启**：端口已被其他 listener 占用时，supervisor 会 `nc: bind: Address already in use`
  然后退出，`service.sh` 再把它拉起来，日志里循环刷失败。现在启动前先探测端口，已被服务时直接驻留等待，不再抢绑。

## 1.0.0

首个版本。

### 通道
- root 命令、任意文件读写、上传下载
- 流式输出、后台任务、换 uid 执行
- token 校验，只监听 `127.0.0.1:47777`
- 守护进程掉线重拉、处理器自检失败回退

### 框架
- `bin/ascend-fw.dex`：`app_process` + 反射调 binder
- 包信息、包列表、强停、启动并置前、广播、当前用户
- 设置读写：`set get|put|del`

### 自检
- `ascend doctor`，支持 `--json`，区分故障与系统限制

### 修复
- 守护进程和处理器启动时 `cd /`：模块目录被删除后工作目录失效（`getcwd` 失败），
  会让派生出的进程全线异常
- `bridge.sh` 自检回退逻辑写反：监听器正常在跑时反而回退成最简处理器，
  导致 `__FW__` 路由消失、框架桥全线失效。移除该自动回退。

### 插件
- 状态条、通道面板、日志面板、复制诊断
