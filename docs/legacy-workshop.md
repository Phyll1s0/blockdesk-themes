# 湖畔工坊与旧版工具 · v0.10.0

这是旧版独立组件的使用记录。运行命令前请回到仓库根目录。新版主题包请看[景匣首页](../README.md)。

「六分街 · 录像店」是一套可交互的 Mac 桌面主题。点抽屉进入访达，点收音机打开音乐。终端、Chrome 和访达图标可以单独启用或恢复。

[下载 v0.10.0](https://github.com/Phyll1s0/scene-pack/releases/tag/v0.10.0) · [Chrome 安装](chrome.md) · [终端设置](../skills/blockdesk-theme/references/terminal.md) · [主题格式](../skills/blockdesk-theme/references/format.md)

![六分街桌面和主题 Dock](sixth.png)

## 先试哪一部分

| 想改的地方 | 从这里开始 |
| --- | --- |
| Chrome 的标签栏、新标签页或 Google 搜索页 | 按[组件说明](chrome.md)加载对应目录，无需编译 Mac 端。 |
| Apple 终端 | 用[终端脚本](../skills/blockdesk-theme/scripts/terminal.swift)生成唱片背景和配色。 |
| Mac 桌面、Dock 和访达目录图标 | 从[源码](https://github.com/Phyll1s0/scene-pack/archive/refs/tags/v0.10.0.zip)构建「湖畔工坊」。 |
| 自己设计一套外观 | 使用 [Codex Skill](../skills/blockdesk-theme/SKILL.md) 或直接运行[主题工具](../skills/blockdesk-theme/scripts/theme.py)。 |

## Mac 桌面

需要 macOS 14 或更高版本和 Xcode 命令行工具。在源码根目录运行。构建使用本机架构和临时签名。预览使用示例文件，输出目录需为新目录。

```sh
bash build.sh
export BLOCKDESK_ENGINE="$PWD/.build/湖畔工坊.app/Contents/MacOS/Workshop"
"$BLOCKDESK_ENGINE" --preview tape .build/sixth-preview
open .build/sixth-preview
```

要试用，请先退出正在运行的工坊。在同一终端选择录像店并启动，保留系统 Dock、墙纸和登录项设置。

```sh
"$BLOCKDESK_ENGINE" --theme tape
open .build/湖畔工坊.app --args --desktop --no-system-change
```

- **⌃⌥L** 进出场景，**H** 显示物件名称。场景会覆盖主屏桌面图标，文件仍由访达管理。
- **⌃⌥D** 显示或收起主题 Dock。切到其他应用时，把指针移到屏幕底边也可以唤出。前四格支持 **⌃⌥1–4**。
- 在录像店 Dock 点「启动台」可打开系统 Launchpad。图标排列和启动台界面由 macOS 管理。找不到 Launchpad 时显示应用菜单。
- 从菜单栏的工坊标记进入「桌面风格」可切换主题，选择「上一个风格」可撤销切换。

## 访达

点文件夹或在场景里按空格，直接用访达打开桌面。右键点 Dock 文件夹可选下载、文稿等位置。按住 **⌥ Option** 点击才临时打开工坊的文件浏览器。

| 访达文件夹图标 | ⌥ 点击的可选视图 |
| --- | --- |
| ![图标设计稿与 Dock 示例，实际适配六个标准目录](finder.png) | ![工坊内的文件浏览器](cabinet.png) |

正常启动后，选工坊菜单的「访达 → 应用文件夹图标」。仅处理个人目录下已有的桌面、文稿、下载、图片、影片和音乐。自定义图标和符号链接会跳过。访达的字体、工具栏、侧栏和搜索保持系统设置。

图标在工坊退出后仍然保留。换主题后可再次应用。卸载前点「恢复文件夹图标」，只还原仍由工坊管理的图标。也可以在上面的终端中分别执行。

```sh
"$BLOCKDESK_ENGINE" --finder-folders on
```

```sh
"$BLOCKDESK_ENGINE" --finder-folders off
```

## Apple 终端

![终端的唱片背景底图](vinyl.png)

从源码根目录运行下列命令，给新窗口使用「六分街 · 唱片」描述文件。已有窗口保持原样。脚本会保留原配置的字体、键盘和 Shell 设置。

```sh
swift skills/blockdesk-theme/scripts/terminal.swift apply
```

如需恢复，在同一目录运行 `swift skills/blockdesk-theme/scripts/terminal.swift restore`。详见[预览和恢复说明](../skills/blockdesk-theme/references/terminal.md)。

## Chrome

![茶楼和日蚀新标签页](scenes.png)

**直接访问 Google 首页需要启用 `google-site/`。** 标签栏配色由 `theme/` 提供，茶楼与日蚀轮换由 `newtab/` 提供。下载或导出文件后，还需在 Chrome 里[分别加载](chrome.md)。

## 设计和导出

将包含 `SKILL.md` 的 `blockdesk-theme` 文件夹放入 `~/.codex/skills/`。自定义了 `CODEX_HOME` 时，放入它的 `skills/` 目录。也可用 Python 3.9+ 在仓库根目录直接校验和导出。

```sh
python3 skills/blockdesk-theme/scripts/theme.py check macos/Resources/Sixth.blockskin
python3 skills/blockdesk-theme/scripts/theme.py chrome macos/Resources/Sixth.blockskin sixth-chrome
```

`.blockskin` 保存插画、配色和[点击区域](../examples/sixth-zones.json)。动作从预设列表选择，主题不能执行自定义脚本。分享前请核对图片授权及元数据，勿上传本机恢复记录。

## 正常使用与卸载

退出试用后，可将 `.build/湖畔工坊.app` 复制到「应用程序」再打开。正常启动默认临时隐藏系统 Dock，将自动显示延迟设为 86400 秒。应用和恢复设置时系统 Dock 可能短暂重启。保留系统 Dock 可在「Dock 与显示器」中关闭自动隐藏。

「系统墙纸跟随主题」支持本地单张 PNG 或 JPEG，请保留原图。「登录时进入工坊」仅在用户登录后启动，开机验证和锁屏仍由系统控制。

卸载前分别恢复访达、终端和 Chrome。接回原显示器并回到原桌面空间，关闭墙纸同步和登录项，选「退出并还原系统 Dock」。意外退出后可重新打开再正常退出。临时切换系统 Dock 可按 **⌥⌘D**。

## 测试与许可

在 Mac 登录会话中运行 `bash tests/check.sh`、`bash tests/header.sh`、`bash tests/finder.sh` 和 `swift skills/blockdesk-theme/scripts/terminal.swift test`。用 `python3 tests/chrome.py` 检查浏览器导出。

[MIT 许可](../LICENSE)适用于项目中可授权的代码、文档和素材。[桌面创作记录](art.md)和[浏览器插画](art-directions.md)收录了生成提示词。项目受《绝区零》启发，与游戏官方无关联。商标和预览中的应用图标归各自权利人所有。
