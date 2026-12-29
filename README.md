# Blockdesk Themes

**设计一套主题，在 Mac 桌面和 Chrome 里一起用。** 把想要的场景和交互告诉 Codex，Skill 会将设计保存为一个 `.blockskin` 文件。用同一份文件，你可以预览交互桌面，也可以导出 Chrome 扩展包。

[下载 v0.9.0](https://github.com/Phyll1s0/blockdesk-themes/releases/tag/v0.9.0) · [主题格式](skills/blockdesk-theme/references/format.md) · [Chrome 安装与卸载](docs/chrome.md) · [五幅场景与提示词](docs/art-directions.md)

![六分街录像店的 Mac 桌面，带主题顶栏和 Dock](docs/sixth.png)

| Mac 储物柜 | Chrome |
| --- | --- |
| ![文件夹变成不同标签的录像带](docs/cabinet.png) | ![Chrome 五个新标签页场景](docs/scenes.png) |

## 从哪里开始

| 想做什么 | 下载与用法 |
| --- | --- |
| 直接试用 Chrome 版 | 解压 [Blockdesk-Sixth-Chrome.zip](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v0.9.0/Blockdesk-Sixth-Chrome.zip)，按[安装指南](docs/chrome.md)选择需要的组件。无需编译 Mac 程序。 |
| 让 Codex 设计新主题 | 解压 [blockdesk-theme-skill.zip](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v0.9.0/blockdesk-theme-skill.zip)，将含 `SKILL.md` 的整个 `blockdesk-theme` 文件夹放进 `~/.codex/skills/`。如果自定义了 `CODEX_HOME`，请放进其 `skills/` 目录。 |
| 研究一个完整主题 | [Sixth.blockskin](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v0.9.0/Sixth.blockskin) 内含录像店插画、配色和 10 个[可点击区域](examples/sixth-zones.json)。 |
| 在 Mac 上使用交互桌面 | 下载 [v0.9.0 源码](https://github.com/Phyll1s0/blockdesk-themes/archive/refs/tags/v0.9.0.zip)，自行编译「湖畔工坊」0.9。此版本未提供经 Apple 公证的可执行文件。 |

安装 [Skill](skills/blockdesk-theme/SKILL.md) 后，在新的 Codex 会话里试试这句话。

> 用 $blockdesk-theme 设计一家雨夜唱片店。橱窗有蓝色霓虹灯，唱片封套用亮橙色。在 Mac 上点收音机打开音乐，点抽屉查看下载。先给我看桌面和储物柜预览，再导出同款 Chrome 新标签页。

## 制作和导出主题

Skill 和命令行共用一套[主题工具链（harness）](skills/blockdesk-theme/scripts/theme.py)，可以反复修改、校验、预览和导出。以下命令使用 Python 3.9+，在源码根目录执行。输出文件和目录请用新名称。

```sh
python3 skills/blockdesk-theme/scripts/theme.py check Sixth.blockskin
python3 skills/blockdesk-theme/scripts/theme.py chrome Sixth.blockskin sixth-chrome
```

输出目录包含三个独立组件。`theme/` 改变浏览器外观，`newtab/` 替换新标签页，`google-site/` 为 Google 页面添加样式。可以单独安装。导出不会自动修改浏览器，安装前请查看[各组件的权限和适用范围](docs/chrome.md)。

想自己设计场景，可以从下面的星港示例开始。把 `Orbit.png` 换成自己的横向 PNG 时，也要按新图重新标注[点击区域](examples/zones.json)。

```sh
python3 skills/blockdesk-theme/scripts/theme.py new station.blockskin \
  --name 星港 --png Orbit.png --zones examples/zones.json \
  --colors 081325 102F41 6CFFE1 B494FF ECFFFF
```

`.blockskin` 是[有固定字段的 JSON](skills/blockdesk-theme/references/format.md)。Mac 上的点击动作只能从预设列表选择，主题不能执行自定义脚本。分享前请确认你有权分发所用图片，并检查图片元数据中是否含有私人信息。

## 在 Mac 上预览和试用

需要 macOS 14 或更高版本和 Xcode 命令行工具。构建使用本机架构和临时签名。预览以示例应用和文件夹渲染三种屏幕尺寸，保留当前桌面设置。

```sh
bash build.sh
export BLOCKDESK_ENGINE="$PWD/.build/湖畔工坊.app/Contents/MacOS/Workshop"
python3 skills/blockdesk-theme/scripts/theme.py preview Sixth.blockskin .build/sixth-preview
open .build/sixth-preview
```

首次试用可在同一终端运行以下命令。第一条会记住录像店主题，第二条以保留系统 Dock、墙纸和登录项设置的方式启动。若工坊已在运行，请先退出。

```sh
python3 skills/blockdesk-theme/scripts/theme.py switch tape
open .build/湖畔工坊.app --args --desktop --no-system-change
```

按 **⌃⌥L** 进入或离开场景，按 **H** 显示可点击的物件。点台灯切换照明，点录像带打开储物柜。第三方应用入口需要对应软件已安装。

| 日常操作 | 用法 |
| --- | --- |
| 切换或导入主题 | 点工坊顶栏的主题名，或点系统菜单栏的主题标记 → 桌面风格 |
| 在其他应用里呼出 Dock | 把指针移到屏幕底边，或按 ⌃⌥D |
| 切换常用应用 | ⌃⌥1 至 ⌃⌥4 对应前四格。拖入 `.app` 可固定，拖动图标可排序。 |
| 浏览文件 | 在场景里按空格。单击进入文件夹，双击打开文件，⌘F 搜索当前目录。 |
| 撤销上次主题切换 | 选「上一个风格」，或运行 `python3 skills/blockdesk-theme/scripts/theme.py undo` |

主屏场景会覆盖桌面图标，文件仍由访达管理。工坊从系统 Dock 和运行中的应用建立列表，固定和排序只保存在工坊。切到其他应用时，系统菜单栏保留该应用的菜单。独占全屏下，主题 Dock 或菜单栏装饰可能不可见。

## 在访达里使用工作台

在菜单栏的工坊标记中打开「工作台」。开启「默认用访达打开」，点工作台就会使用访达的原生窗口、字体、排序和搜索。按住 Option 点击可临时改用另一种视图。目录不存在时默认打开桌面。需要示例目录时，可自行运行以下命令。

```sh
mkdir -p "$HOME/Desktop/方境 · 工作台"/{项目,笔记,声音,影像}
```

「文件夹图标跟随主题」是独立选项，仅适用于上述五个目录。程序使用 macOS 的文件图标接口，跳过符号链接和无法确认来源的自定义图标。原图标记录在本机的 `~/Library/Application Support/Blockdesk Workshop/FinderIcons.plist`。图标在退出后保留，卸载前关闭选项可恢复仍由工坊管理的图标。访达的工具栏和侧栏仍由系统绘制。

## 正常使用与恢复

退出试用后，可将 `.build/湖畔工坊.app` 复制到「应用程序」再打开。**正常启动默认临时隐藏系统 Dock**。墙纸同步和登录启动需要另行开启。

- **系统 Dock**　工坊临时开启 `autohide`，将 `autohide-delay` 设为 86400 秒。应用和恢复设置时系统 Dock 可能短暂重启。可在「Dock 与显示器」关闭自动隐藏，或从菜单栏选择「暂停工坊并还原系统 Dock」。若工坊和[还原助手](DockSession.swift)同时异常退出，重新打开工坊再正常退出。急需系统 Dock 时可按 ⌥⌘D。
- **墙纸**　「系统墙纸跟随主题」作用于当前连接的显示器，支持单张本地 PNG 或 JPEG。请保留原图。关闭同步、暂停或正常退出时，工坊会尝试恢复原图并保留手动更换的墙纸。若已断开显示器或切换桌面空间，请接回原屏、回到原空间再尝试恢复。
- **登录**　「登录时进入工坊」在用户登录后启动。若同时开启墙纸同步，注销或关机时可能保留主题墙纸。锁屏和开机验证由 macOS 控制。卸载前请关闭墙纸同步和登录项，再正常退出。

## 开发与许可

在 Mac 登录会话中运行 `bash tests/check.sh` 检查主题打包、渲染、Dock 触发与模拟恢复。`bash tests/header.sh` 测试顶栏布局和按钮。用 `bash tests/finder.sh` 在临时目录中测试访达图标和恢复，用 `python3 tests/chrome.py` 检查浏览器导出。

[MIT 许可](LICENSE)适用于项目中可授权的代码、文档和素材。[场景创作记录](ART.md)收录桌面插画的制作说明。[新标签页画廊](docs/art-directions.md)包含五幅原创场景和提示词。「六分街 · 录像店」受《绝区零》的都市录像店风格启发，使用原创插画，与游戏官方无关联。商标和预览中的应用图标归各自权利人所有。
