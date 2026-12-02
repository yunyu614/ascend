# CHANGELOG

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

### 修复
- `bridge.sh` 自检回退逻辑写反：监听器正常在跑时反而回退成最简处理器，
  导致 `__FW__` 路由消失、框架桥全线失效。移除该自动回退。

### 插件
- 状态条、通道面板、日志面板、复制诊断
