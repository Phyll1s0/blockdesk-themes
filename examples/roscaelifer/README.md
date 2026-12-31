# 07 频道的车站主题

想直接看效果，安装景匣 1.10 后点击「预览星港总站」，或运行 `~/.local/bin/scenepack demo station`。不需要下载额外素材。要把同一套原创车站打成文件，在仓库根目录运行 `bash examples/roscaelifer/build.sh --demo ./Starport.scenepack`。行李箱、站台时钟和邮筒都可以点，按 Esc 看频道菜单，B 开仓库，Tab 开轮盘，M 看地图。

## 换成自己的画面

这个模板把界面、热点、日夜色板和进入效果放进同一个 `.scenepack`。本地示例名为「天之算枢 · 罗斯凯利法」。仓库提供界面配置和用 Swift 绘制的图案。请准备自己的十张静态 PNG。

| 文件 | 用在什么地方 |
| --- | --- |
| `dawn.png`、`day.png`、`dusk.png`、`night.png` | 四个时段的桌面和可选的新标签页 |
| `menu-dawn.png`、`menu-day.png`、`menu-dusk.png`、`menu-night.png` | 打开 Esc 菜单后的近景。画面右侧留给频道卡，底部留给操作栏 |
| `finder.png`、`finder-dark.png` | 访达的浅色和深色背景。终端复用深色背景 |

准备好素材后，在仓库根目录执行以下命令。需要 macOS、Swift 和 Python 3.9 或更高版本。

```sh
bash examples/roscaelifer/build.sh ./art ./Station.scenepack
python3 -IB pack/pack.py check ./Station.scenepack
python3 -IB pack/pack.py wear ./Station.scenepack --dry-run
```

输出路径需未被占用。前两步只打包和检查，第三步在本机预览联动范围。包的原图按原始字节保存。如果超过体积限制，先检查是否有重复图，参见[格式说明](../../skills/scene-pack/references/worlds.md)。

## 改一处试试

- 在 [manifest.json](manifest.json) 的 `interface` 删掉 `inventory`，应用仓库会回到默认布局。其余界面保持独立。`channel` 为两位数字。主题只选择内置界面，不执行外部脚本。
- 按本地时间 05:30、08:00、17:00、20:00 分别进入清晨、白天、黄昏和夜晚。在清单里改四个开始时间即可。
- `entry.events` 只留 `switch`，就只在切入主题时播放电视开机效果。加上 `unlock` 后，如果这台 Mac 已启用解锁效果，通过系统验证后也会播放。移除 `entry` 即可沿用个人效果。不包含、更换或导出用户的解锁视频。
- [zones.json](zones.json) 的坐标以原图左上角为原点，按宽高比例填写。点人像打开主菜单，点行李机进入应用，点车站入口打开终端。请按自己的画面校准七个区域。
- [Art.swift](Art.swift) 绘制 14 张上下栏图案以及菜单、地图、仓库底纹和频道卡。四个常用应用和轮盘位置来自本机，应用图标沿用原图。
- [palette.json](palette.json) 定义五个基础颜色和编辑器、终端、阅读区的覆盖值。应用连接方法见[配色指南](../../skills/scene-pack/references/applications.md)。

## 验收

首次导入先看联动预览。换入后按 Esc、B、Tab 和 M，检查右侧常用栏、菜单、仓库、轮盘和地图。切到另一套，再切回来。确认前一套的边栏和进入效果没有留下。用 `scenepack status` 核对 `worldPhase`、`barLayers`、`expectedBarLayers`、`switchEffect` 和 `unlockEffect`。预览或切换时播放成功，只能证明对应入口能用。解锁仍需在 Mac 上单独验证。
