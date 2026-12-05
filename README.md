# Ascend

Android 容器的 root 通道。KernelSU 模块 + dsh-go 插件。

容器里的进程是普通 app 身份，`ascend` 通过本机回环和 token 校验，把命令交给系统侧的 root 守护进程执行。

## 特性

- **命令**：任意 shell 命令以 root 执行，可换 uid
- **文件**：上传、下载、任意路径读写
- **任务**：后台运行、查看日志、结束进程
- **框架**：包信息、包列表、强停应用、启动并置前、发广播、当前用户、设置读写
- **自检**：`ascend doctor` 逐项实测，区分故障与系统限制

## 安装

### 模块

```sh
# KernelSU / Magisk → 模块 → 从本地安装 ascend-v1.0.0.zip
```

安装后重启，或在模块页点「操作」。

不用 zip 也可以直接铺：

```sh
su -c 'sh /path/to/ascend/install.sh'
```

### 插件

两种装法，都指向 `plugin/local-ascend/`：

```
dsh plugin --profile web add plugin/local-ascend
```

或在 App 里手动导入 npm pack 打出的 `dist/local-ascend-1.0.3.tgz`：

```
cd plugin/local-ascend && npm pack --pack-destination ../../dist
```

装完重启一次引擎（`lib/` 改动不热加载）。插件只是界面层，真正的 root 能力在模块里。

## 命令

```sh
ascend '<命令>'                       # root 执行
ascend --stream 'logcat -v time'      # 流式输出
ascend --timeout 30 '<命令>'          # 超时结束
ascend --as 2000 '<命令>'             # 换 uid
ascend --bg '<命令>'                  # 后台任务
ascend --jobs / --job <id> / --kill <id>
ascend --put <本地> <远端>
ascend --get <远端> [本地]
ascend --status                       # 通道是否可用
ascend doctor [--json]                # 能力自检
```

框架操作：

```sh
ascend fw pkg-info <包>
ascend fw pkg-list [--third]
ascend fw pkg-uninstall <包> [--keep]
ascend fw pkg-clear <包>
ascend fw pkg-grant <包> <权限>
ascend fw app-start <包|包/类>
ascend fw app-stop <包>
ascend fw app-broadcast <动作>
ascend fw user-current
ascend fw probe

ascend set get <global|secure|system> <键>
ascend set put <global|secure|system> <键> <值>
ascend set del <global|secure|system> <键>
```

## 配置

模块目录下的 `config.sh`：

```sh
APP_PACKAGE=""   # 容器应用包名，留空自动探测
```

## 协议

客户端连接 `127.0.0.1:47777`，第一行是 token（容器 `~/.ascend/token`），之后：

| 载荷 | 行为 |
|---|---|
| `<命令>` | `sh -c` 以 root 执行 |
| `__FW__ <参数>` | 框架桥 |

输出后跟 `__RC__<退出码>`。

## 兼容性

Android 12 及以上，KernelSU 或 Magisk。已在 Android 17 / HyperOS 4（Redmi）实测。

`pm`、`am`、`settings`、`input`、`cmd` 在部分定制系统上被拦截（返回 `Failed transaction`），
这类操作请用 `fw` / `set` 子命令。

## 安全

- 只监听 `127.0.0.1`，外部不可达
- 每个连接校验 48 字符随机 token
- 守护进程以 root 运行，token 泄露等于 root 泄露

## 构建

```sh
./build.sh    # src/AscendFw.java → module/bin/ascend-fw.dex
./pack.sh     # dist/ascend-v<版本>.zip
```

需要 `javac` 和 `r8.jar`，用 `R8=/path/to/r8.jar ./build.sh` 指定，或放在常见位置自动查找。

## 结构

```
module/      KernelSU 模块（service.sh / bridge.sh / conn.sh / lib.sh / bin/）
src/         框架桥源码
client/      容器客户端
plugin/      dsh-go 插件
```

## License

MIT
