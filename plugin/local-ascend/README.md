# 提权通道（dsh-go 插件）

把 KernelSU 模块 `ascend` 的状态和能力画在 dsh-go 的界面上。
插件本身没有任何特权：它只调用容器里的 `ascend` 客户端。

## 装

```sh
dsh plugin --profile web add <这个目录>
```

装在别的机器上时，插件会在这些位置找客户端：
`/usr/local/bin/ascend`、`~/.local/bin/ascend`、`/usr/bin/ascend`。
都找不到时面板会提示「容器里没有 ascend，先装模块」，不会崩。

装完如果界面没变化，去 App 的「引擎」页重启一次引擎（`lib/` 里的代码改动要重启才加载）。

## 界面

| 位置 | 内容 |
|---|---|
| 输入框上方 | `root ● 通道正常` / `root ○ 通道断开`，每分钟探一次，带颜色 |
| 全部功能 / 对话详情页「插件」页签 / 聊天页插件胶囊 → Root 通道 | 状态卡（正常/断开 + 体检分数）、设备信息（机型/系统/内核/SELinux/运行时长/data 分区）、逐项能力列表、重新体检、复制诊断 |
| 全部功能 → 提权通道 → 桥日志 | `/data/local/tmp/ascend.log` 最近 28 行 |
| 输入框上方「复制诊断」胶囊 | 把体检结果 + 设备信息复制到剪贴板 |
| 加号面板 | 「体检」跳主面板并刷新，「日志」跳日志面板 |

聊天页插件胶囊（`chat.panel`）要较新的 App；老版本会忽略这个位置，其余入口照常。

体检结果缓存 30 秒，避免每次打开面板都跑一遍。

## 依赖

- dsh-go 本机引擎（`/etc/dsh-app/runtime.json` 存在才有原生界面）
- KernelSU 模块 `ascend` ≥ 1.0.4
- 引擎兼容 `dsh` 0.2.1-rc.2 以上、0.4 以下（含 0.3 线）
- 容器内 `/usr/local/bin/ascend`（模块的 client-watch 会自动铺）

## 卸载

```sh
dsh plugin --profile web remove local-ascend
```
