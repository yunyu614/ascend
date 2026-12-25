# Ascend

<p align="center">
  <strong>给 DSH Go 一条通往 Android Root 的本机通道。</strong><br>
  一个 Root 模块，一个 DSH Go 插件，把容器和系统侧连接起来。
</p>

<p align="center">
  <img alt="Android 12+" src="https://img.shields.io/badge/Android-12%2B-3DDC84?logo=android&logoColor=white">
  <img alt="KernelSU / Magisk" src="https://img.shields.io/badge/Root-KernelSU%20%2F%20Magisk-222222">
  <img alt="DSH Go" src="https://img.shields.io/badge/DSH%20Go-Plugin-6C5CE7">
  <img alt="MIT" src="https://img.shields.io/badge/License-MIT-blue">
</p>

---

## 目录

- [Ascend 是什么？](#ascend-是什么)
- [能做什么？](#能做什么)
- [工作方式](#工作方式)
- [安装与连接](#安装与连接)
- [常用命令](#常用命令)
- [DSH Go 插件面板](#dsh-go-插件面板)
- [配置](#配置)
- [安全说明](#安全说明)
- [常见问题](#常见问题)
- [兼容性](#兼容性)
- [开发与构建](#开发与构建)
- [License](#license)

---

## Ascend 是什么？

DSH Go 的 Android 容器通常以普通应用身份运行。手机即使已经 Root，容器里的进程也不一定能直接使用系统 Root 权限。

**Ascend 是连接两边的桥。**

- **Root 模块**安装在 KernelSU 或 Magisk 中，在 Android 系统侧启动 Root 服务。
- **DSH Go 插件**安装在 DSH Go 中，展示通道状态、设备信息、能力体检和运行日志。
- **容器客户端**提供 `ascend` 命令，让容器内的程序通过本机通道请求系统侧执行操作。

模块负责真正的 Root 执行，插件负责状态与交互。插件本身不持有 Root 权限。

## 能做什么？

| 能力 | 用途 |
| --- | --- |
| Root Shell | 执行系统命令，可指定 UID、设置超时或流式输出 |
| 文件传输 | 在容器与 Android 系统侧之间上传、下载文件 |
| 后台任务 | 启动任务、查看任务日志、结束任务 |
| 应用与框架 | 查询包信息、列出应用、启动或强停应用、发送广播 |
| 系统设置 | 读取、修改或删除 global / secure / system 设置项 |
| 能力体检 | 检查 Root 身份、文件读写、框架桥和系统能力 |
| DSH Go 面板 | 查看连接状态、设备信息、体检结果和桥接日志 |

## 工作方式

```mermaid
flowchart LR
    A["DSH Go 容器"] --> B["ascend 客户端 / 插件"]
    B -->|"127.0.0.1 + Token"| C["Ascend Root 模块"]
    C --> D["Android 系统"]
    D --> C
    C --> B
```

1. 模块在系统侧启动 Root 桥接服务。
2. 容器客户端连接本机回环地址，并提交 Token。
3. Token 验证通过后，系统侧以 Root 身份执行请求并返回结果。
4. 插件读取客户端状态，展示连接情况和诊断信息。

不需要公网服务器，也不需要把 Root 服务暴露给局域网。

---

## 安装与连接

建议按顺序操作：**先装模块，再装插件，最后做体检。**

### 1. 安装 Root 模块

1. 打开仓库的 [Releases](https://github.com/yunyu614/ascend/releases)。
2. 下载最新版本的 `ascend-v版本号.zip`。
3. 打开 KernelSU 或 Magisk 的模块管理页面，选择“从本地安装”。
4. 选择下载的 ZIP，安装完成后重启手机。

请以 Releases 中实际发布的文件名为准。

### 2. 安装 DSH Go 插件

二选一即可。

**方式 A：从仓库目录安装**

在 DSH Go 所在的终端环境中，进入仓库根目录执行：

```sh
dsh plugin --profile web add plugin/local-ascend
```

**方式 B：导入插件包**

在仓库根目录执行：

```sh
cd plugin/local-ascend
npm pack --pack-destination ../../dist
```

然后在 DSH Go 的插件管理界面中，导入生成的 `dist/local-ascend-1.0.4.tgz`。版本号变化时，以 `plugin/local-ascend/package.json` 和实际生成的文件名为准。

### 3. 重启 DSH Go 引擎

插件安装或更新后，进入 DSH Go 的引擎管理页面，重启一次引擎，让插件代码重新加载。

### 4. 检查连接

打开 DSH Go 的 Ascend 面板，查看 Root 通道状态。也可以在容器终端执行：

```sh
ascend --status
ascend doctor
```

- **通道正常**：客户端已找到，Root 桥接服务可以连接。
- **通道断开**：检查模块是否启用、手机是否重启，以及容器客户端是否存在。
- **体检有警告**：部分 ROM 可能限制个别系统命令；以体检输出中的说明为准。

---

## 常用命令

以下命令均在 DSH Go 容器终端中执行。尖括号中的内容需要替换为实际参数。

### 基础与诊断

```sh
# 查看通道状态
ascend --status

# 机器可读的状态（插件用它判断通道，不依赖中文文案）
ascend --status --json

# 客户端版本
ascend --version

# 检查 Root 与系统能力
ascend doctor

# 输出 JSON 体检结果
ascend doctor --json

# 以 Root 执行命令
ascend 'id'

# 查看 Android 版本
ascend 'getprop ro.build.version.release'
```

### 命令执行与任务

```sh
# 流式输出，适合 logcat 等持续输出命令
ascend --stream 'logcat -v time'

# 30 秒超时
ascend --timeout 30 '某条命令'

# 指定 UID 执行
ascend --as 2000 'id'

# 启动后台任务
ascend --bg '某条耗时命令'

# 查看后台任务
ascend --jobs

# 查看指定任务日志
ascend --job <任务ID>

# 结束指定任务
ascend --kill <任务ID>
```

### 文件传输

```sh
# 从容器上传到 Android 系统路径
ascend --put ./example.txt /data/local/tmp/example.txt

# 从 Android 系统路径下载到容器
ascend --get /data/local/tmp/example.txt ./example.txt
```

### pm / am（ROM 裁掉 shellCommand 时的等价入口）

部分 ROM（实测 HyperOS 4 / Android 17）把系统服务的 `shellCommand` 事务从 AIDL 接口里删掉了，
`pm`、`am` 二进制会直接报 `Failed transaction (2147483646)`。Ascend 把常用子命令翻译成具体
binder 调用，命令照旧敲：

```sh
# 与 pm 等价的子集
ascend pm list packages            # 支持 --third / -3
ascend pm path <包名>
ascend pm uninstall <包名> [--keep]
ascend pm clear <包名>
ascend pm grant <包名> <权限> / pm revoke <包名> <权限>
ascend pm enable <包名> / pm disable <包名> [--user N]
ascend pm dump <包名>

# 与 am 等价的子集
ascend am start <包名|包/类>
ascend am force-stop <包名>
ascend am kill <包名>
ascend am broadcast <动作>
ascend am stack                   # 当前任务栈（taskId + 包名）
ascend am task-kill <taskId>
```

网关先走框架桥，桥不认这条子命令时自动退回系统二进制，原始报错照常透出。

### 应用与系统设置

```sh
# 查询应用包信息
ascend fw pkg-info android

# 列出已安装应用
ascend fw pkg-list

# 列出第三方应用
ascend fw pkg-list --third

# 启动应用
ascend fw app-start <包名>

# 强制停止应用
ascend fw app-stop <包名>

# 发送广播
ascend fw app-broadcast <动作>

# 查看当前 Android 用户
ascend fw user-current

# 读取系统设置
ascend set get global device_name

# 修改系统设置
ascend set put system screen_brightness 120

# 删除系统设置项
ascend set del system <键名>
```

Root 命令可以修改系统文件、应用数据和系统设置。执行卸载、清理或写入操作前，请先确认目标和命令含义。

## DSH Go 插件面板

插件提供以下入口：

- **Root 通道**：连接状态、设备信息、能力体检结果。
- **重新体检**：重新检测当前 Root 桥和系统能力。
- **复制诊断**：复制设备信息与检查结果，便于反馈问题。
- **桥日志**：查看最近的桥接运行日志。

面板同时挂在三个位置：对话详情页的「插件」页签、全部功能页，以及聊天页输入框上方的插件胶囊
（最后一项需要较新的 DSH Go；老版本 App 会忽略这个位置，其余入口照常）。

体检数据会短暂缓存 30 秒，避免每次打开面板都重复执行完整检查；「重新体检」会清掉缓存再取一次。

## 配置

默认会自动探测 DSH Go 容器，一般不需要修改配置。

如果自动探测失败，或设备上存在多个容器，可编辑模块目录中的 `config.sh`，指定容器应用包名：

```sh
APP_PACKAGE=""
```

默认端口为 `47777`，通常不需要修改。服务应保持监听在 `127.0.0.1`。

## 安全说明

Root 权限意味着系统级控制能力，请妥善保管连接凭证：

- 服务仅监听 `127.0.0.1`，不面向局域网或公网开放。
- 每次连接都需要验证随机 Token。
- Token 位于容器的 `~/.ascend/token`。泄露 Token 可能导致 Root 权限被滥用，不要公开分享。
- 插件只是交互入口，不是安全沙箱；通过它执行的命令仍然拥有模块授予的 Root 能力。
- 不理解的命令不要直接执行，尤其是涉及文件删除、权限修改和系统分区的操作。

## 常见问题

<details>
<summary><strong>找不到 ascend 客户端</strong></summary>

确认 Root 模块已安装并启用，然后重启手机。模块会尝试将客户端放入容器的 `/usr/local/bin/ascend`。如果仍然找不到，请确认 DSH Go 容器已正常启动，以及模块是否识别到了正确的 rootfs。
</details>

<details>
<summary><strong>Root 桥没在跑 / 通道断开</strong></summary>

1. 检查 KernelSU / Magisk 中 Ascend 模块是否启用。
2. 重启手机后执行 `ascend --status`。
3. 查看插件的“桥日志”，或检查 `/data/local/tmp/ascend.log`。
4. 运行 `ascend doctor`，保留完整输出以便排查。
</details>

<details>
<summary><strong>插件安装后没有显示</strong></summary>

确认插件已成功安装，然后重启 DSH Go 引擎。当前插件声明的 DSH Go 兼容范围为 `>=0.2.1-rc.2 <0.3.0-0 || >=0.3.0-alpha.1 <0.4.0-0`，覆盖 0.2 与 0.3 两条线。
</details>

<details>
<summary><strong>pm / am / cmd 报 Failed transaction</strong></summary>

部分定制 ROM 会限制这些命令的 shellCommand 事务。这不一定代表 Root 通道失效。可尝试使用 Ascend 的 `fw` 或 `set` 子命令完成对应操作。
</details>

<details>
<summary><strong>如何确认 Root 通道真正可用？</strong></summary>

执行 `ascend doctor`。它会逐项实测能力，并区分真正故障与 ROM 限制项。仅显示“在线”并不代表所有系统能力都可用。
</details>

## 兼容性

- Android 12 及以上。
- KernelSU 或 Magisk。
- DSH Go 插件兼容范围：`>=0.2.1-rc.2 <0.3.0-0 || >=0.3.0-alpha.1 <0.4.0-0`。
- 仓库当前记录的实测环境：Android 17 / HyperOS 4（Redmi）。

不同厂商 ROM 对系统服务、SELinux 和命令行接口的限制不同，具体能力以设备上的 `ascend doctor` 结果为准。

## 开发与构建

构建需要 `javac`、`r8.jar`、Node.js 和 npm。

```sh
# 构建框架桥 DEX 与模块客户端
./build.sh

# 打包 Root 模块 ZIP 和 DSH Go 插件 tgz
./pack.sh
```

如果 R8 不在脚本默认搜索位置：

```sh
R8=/path/to/r8.jar ./build.sh
```

主要目录：

```text
module/                 KernelSU / Magisk 模块
src/                    Android 框架桥源码
client/                 容器内 ascend 命令行客户端
plugin/local-ascend/    DSH Go 插件
zip-templates/          模块 ZIP 安装模板
```

## License

[MIT](LICENSE)

---

<p align="center">
  <strong>Ascend · 让容器与 Android 系统之间，连接得简单一点。</strong>
</p>
