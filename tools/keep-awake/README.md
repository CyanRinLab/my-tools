# keep-awake

让 Windows 电脑不自动睡眠，适合挂着下载、渲染或跑长任务。可以定时停止，也可以等某个程序退出后自动停止。

## 依赖

无。使用 Windows 自带的 PowerShell，不需要管理员权限。`KeepAwake.cmd` 和 `KeepAwake.ps1` 要放在同一个文件夹里。

## 使用方法

双击 `KeepAwake.cmd`，会一直生效到你停止它。需要其他功能时，在仓库根目录带参数运行：

```
.\tools\keep-awake\KeepAwake.cmd [分钟数] [/until 程序名或PID] [/display]
```

出现绿色的 `ACTIVE` 就表示已生效。要提前停止时，在窗口里按回车，或直接关掉窗口。窗口标题会显示已运行时间和剩余时间。

## 参数

| 参数 | 说明 | 默认值 |
| --- | --- | --- |
| `分钟数` | 到时间后自动停止，可以用小数 | 不限时 |
| `/until 程序名或PID` | 程序退出后自动停止；程序必须已经在运行 | 不跟随 |
| `/display` | 屏幕也保持常亮 | 屏幕可以关闭 |
| `/?` | 显示用法 | |

参数可以组合。同时给了分钟数和 `/until` 时，先满足哪个就按哪个停止。

## 示例

```
KeepAwake.cmd 120                    两小时后停止
KeepAwake.cmd /until blender         等 Blender 退出
KeepAwake.cmd 480 /until blender     等 Blender 退出，最多 8 小时
KeepAwake.cmd 60 /display            一小时内屏幕也不关
```

`KeepAwake.cmd 120` 的输出：

```
ACTIVE - Automatic sleep is blocked. The display can turn off.
Stops at 2026-12-27 14:18:00.
You can lock Windows with Win+L. Press Enter here or close this window to stop.
```

## 注意事项

- 停止后只是恢复原来的睡眠行为，不会立刻让电脑睡眠，也不修改系统电源设置。
- 用程序名时，要等所有同名程序都退出才停止；只想跟随其中一个就用 PID（可在任务管理器里查看）。名字里有空格时加引号。
- `/until` 看的是程序是否退出，不是任务是否完成。渲染完仍开着的软件不会触发停止。
- 拦不住手动睡眠、关机，或笔记本合盖触发的睡眠。
- 支持“现代待机”的笔记本用电池且屏幕关闭时，Windows 可能限制防睡眠请求。长任务建议插电运行。

## 实现

`KeepAwake.cmd` 只负责启动 `KeepAwake.ps1`。脚本调用 Windows 的 `SetThreadExecutionState`，启动时设置 `ES_CONTINUOUS | ES_SYSTEM_REQUIRED`（`/display` 再加 `ES_DISPLAY_REQUIRED`），结束时只设置 `ES_CONTINUOUS` 来解除。
