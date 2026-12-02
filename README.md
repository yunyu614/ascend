# Ascend

给跑在容器里的 AI 助手一条**完整的 root 通道**。

KernelSU 模块常驻一个只听回环的 root 服务，容器里的 `ascend` 命令凭 token 调用；
配套一个 dsh-go 原生插件，把通道状态和设备信息直接画在手机界面上。

Android 17 / ColorOS 4 上实测可用。

---

## 为什么会有这个项目

把 root 命令从容器里递到系统侧不难，一句话的事。难的是**递过去之后能干什么**。

这代 ColorOS 把 `pm` / `am` / `settings` / `input` / `cmd` 走的 **shellCommand 事务**
在 system_server 侧掐断了，任何不是 adb 的调用者都会得到：

```
cmd: Failure calling service package: Failed transaction (2147483646)
```

排查下来这跟权限配置无关：

- 换 SELinux 域：`u:r:ksu:s0`、`u:r:shell:s0` 都是同样的失败
- 换 uid：0 和 2000 都是同样的失败
- 同一条通道上 `dumpsys package`、`service call package 1`、`screencap`、`getevent` 全正常

只有 `cmd` 那条路径是死的。所以这个项目做了三件事来绕开它：

| 路线 | 实现 | 覆盖 |
|---|---|---|
| 框架桥 | `bin/ascend-fw.dex`，`app_process` + 纯反射调 binder（普通事务） | 包信息、包列表、强停、启动并置前、广播、当前用户 |
| ContentResolver | 直接调 `content` 命令 | 设置读 / 写 / 删 |
| 直读 | `/proc`、`/data/system`、`dumpsys`、`/dev/input` | 系统状态、进程、输入设备 |

框架桥用反射而不是编译期依赖 SDK，是因为它要在设备上跟着 `app_process` 跑，
不能假设任何 jar 在 `CLASSPATH` 里。

## 能力

`ascend doctor` 会把下面每一条实际跑一遍，不是读配置文件：

```
Ascend 通道体检：9/10 项通过（1 项受 ROM 限制）
✅ root 身份 — uid=0(root) · u:r:ksu:s0 · SELinux Enforcing
✅ 文件读写 — /data/local/tmp 可写
✅ 内核信息 / dumpsys / 截屏 / logcat
✅ 框架桥 binder — IPackageManager / IActivityManager / systemContext
✅ 包信息查询 / 设置读取
⚠️ pm/am 二进制 — 被 COLOR OS 挡，用 fw / content 代替
```

| 能力 | 命令 |
|---|---|
| root 命令 | `ascend 'id'` |
| 流式输出 | `ascend --stream 'logcat -v time'` |
| 后台任务 | `ascend --bg '...'`、`--jobs`、`--job <id>`、`--kill <id>` |
| 上传下载 | `ascend --put a b`、`--get a [b]` |
| 换 uid | `ascend --as 2000 '...'` |
| 包信息 / 列表 | `ascend fw pkg-info <包>`、`fw pkg-list --third` |
| 启动 / 强停 / 广播 | `ascend fw app-start <包>`、`fw app-stop <包>`、`fw app-broadcast <动作>` |
| 设置 | `ascend set get|put|del <ns> <键> [值]` |
| 框架桥自检 | `ascend fw probe` |
| 体检 | `ascend doctor [--json]` |

## 安装

### 模块

```sh
# KernelSU / Magisk 管理器 → 模块 → 从本地安装 dist/ascend-v1.0.0.zip
```

装完重启，或在模块页点「操作」（跑 `action.sh`）。也可以不用 zip 直接铺：

```sh
su -c 'sh /root/workspace/ascend/install.sh'
```

### 配置

模块目录下 `config.sh`：

```sh
APP_PACKAGE=""   # 容器应用包名，留空 = 自动探测 /data/user/0/*/files/runtime/rootfs
```

不配也能用，`lib.sh` 会 glob 任意带 `files/runtime/rootfs` 的应用。

### 插件

```sh
dsh plugin --profile web add plugin/local-ascend
```

装完界面没变化就去 App 的「引擎」页重启一次引擎（`lib/` 改动不会热加载）。

| 位置 | 内容 |
|---|---|
| 输入框上方 | `root ● 通道正常` / `root ○ 通道断开`，每分钟探一次 |
| 全部功能 → Ascend 通道 | 状态卡、设备信息（机型/系统/内核/SELinux/运行时长/data）、能力列表、重新体检、复制诊断 |
| 全部功能 → 桥日志 | `/data/local/tmp/ascend.log` 最近 28 行 |
| 加号面板 | 体检、日志 |

插件自身没有任何特权，只调容器里的 `ascend`；找不到客户端时给安装提示而不是崩掉。

## 协议

客户端连 `127.0.0.1:47777`，第一行 token（容器 `~/.ascend/token`，桥从容器 rootfs
读同一个文件），之后：

| 载荷 | 行为 |
|---|---|
| `<命令>` | `sh -c` 以 root 执行 |
| `__FW__ <参数...>` | `app_process` 跑 `AscendFw`，走框架桥 |

输出后跟 `__RC__<退出码>`。

## 结构

```
module/                 # 安装到 /data/adb/modules/ascend/
  module.prop
  service.sh            # late_start 起 supervisor + 客户端守护
  bridge.sh             # nc 监听、掉线重拉、payload 刷新、自检失败回退
  conn.sh               # 协议处理器（token、__FW__ 路由、退出码）
  conn.legacy.sh        # 极简处理器，自检失败时回退
  lib.sh                # 日志、rootfs/token 查找、二进制铺设
  client-watch.sh       # inotifyd 事件驱动，保持容器客户端最新
  action.sh             # 模块页「操作」：一键拉桥
  uninstall.sh
  bin/ascend-fw.dex     # 框架桥
  ascend                # 容器客户端（自动铺到 rootfs/usr/local/bin）
src/AscendFw.java       # 框架桥源码（纯反射）
client/ascend           # 客户端源码
plugin/local-ascend/    # dsh-go 插件
zip-templates/          # META-INF 安装器
```

## 构建

```sh
./build.sh    # 编译 src/AscendFw.java → module/bin/ascend-fw.dex
./pack.sh     # 生成 dist/ascend-v<版本>.zip 和插件包
```

`R8` 路径在 `build.sh` 顶部改。

## 安全模型

- 只监听 `127.0.0.1`，外部网络不可达
- 每个连接校验 48 字符随机 token（容器侧生成，0600）
- 没有 token 的连接只会拿到 `AUTH_FAIL`
- 桥以 root 运行，**token 泄露等于 root 泄露**，别把它贴进日志或提交

## 已知限制

- `pm` `am` `settings` `input` `cmd` 在本 ROM 上不可用（见上文），用 `fw` / `set` 代替
- 启动应用走 `startActivityAsUser` + `moveTaskToFront`，锁屏或系统后台启动策略下可能不抢到焦点
- zip 安装器是最小实现（不依赖 Magisk 的 `util_functions`），没有在每台设备上验证过；
  调试时用 `install.sh` 直接铺文件更稳
- SELinux 域切换试过但放弃了：从守护进程派生的 shell 里写 `/proc/self/attr/current`
  会让进程静默死亡，同样的代码用 `su -c` 启动却正常，环境不可靠就不放进产品

## 许可

MIT
