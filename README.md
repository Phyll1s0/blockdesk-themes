# <img src="docs/scene-icon.png" width="44" alt=""> 景匣 ScenePack

在 Mac 桌面点一下灯，天就暗了。点木箱打开访达，点小屋的门打开菜单。常用的几个应用就在手边，图标还是你熟悉的样子。

[逛主题馆](https://phyll1s0.github.io/scene-pack-themes/) · [下载景匣正式版](#安装景匣) · [试试麦灯谷](#先在窗口里试) · [做自己的主题](#做自己的主题) · [暂停或还原](#怎么关掉)

> **Linux 独立预览版**：[使用说明](linux/README.md) · [原生探索](linux/EXPLORER.md) · [v5 布局](docs/skinpack-v5.md) · [v6 互动世界](docs/skinpack-v6-play.md)。Linux 版运行独立 Sway/GTK 会话，不替换外层桌面。

[![麦灯谷的黄昏，河岸、亮灯的小屋和底部快捷栏](docs/creator/dusk-scene.webp)](examples/lantern-valley/)

**[下载景匣 1.11.0 · Mac 版](https://github.com/Phyll1s0/scene-pack/releases/tag/macos-v1.11.0)**，再双击打开[麦灯谷主题包](https://raw.githubusercontent.com/Phyll1s0/scene-pack/macos-v1.11.0/examples/lantern-valley/Lantern-Valley.scenepack)。这套主题约 12.4 MB，有清晨、白天、黄昏和夜晚四幅场景。想先试试物品栏和右侧常用栏，可以在独立窗口里操作。

## 先在窗口里试

准备一台装有 Xcode 命令行工具的 Mac，在终端运行下面四行。窗口里有麦灯谷、星港总站和方块原野，关闭就结束。它只用示例应用，不接管桌面、Dock 或锁屏。

```sh
git clone --depth 1 --branch main https://github.com/Phyll1s0/scene-pack.git scene-pack-trial
cd scene-pack-trial
bash demo/channel/try.sh "$HOME/景匣试用.app"
open "$HOME/景匣试用.app"
```

| 点门或按 `Esc` | 按 `E` 或 `B` 看应用 |
| --- | --- |
| ![居中主菜单和时段选择](docs/creator/day-menu.webp) | ![应用背包保留 Mac 图标，下面是可编辑的快捷位](docs/creator/day-inventory.webp) |

<img src="docs/creator/rail.png" width="48" align="right" alt="麦灯谷的右侧常用栏">

- 点底部空格添加应用，右键换一个。前八格是快捷位，第九格打开背包。
- 点任一应用模拟打开，或按 `⌘R` 试右侧常用栏。点顶部箭头回到场景，点底部箭头收起。
- 点窗口的「切换主题」，也可以按 `⌘]` 和 `⌘[`。换到星港总站，再按 `Esc`、`B` 和 `Tab`，看看同一组操作怎样变成频道、仓库和分区轮盘。

[用自己的包对照试](demo/channel/#在-mac-上试操作) · [看 25 秒的星港演示](demo/channel/screens/preview.mp4) · [在浏览器里逛璃月港](https://phyll1s0.github.io/scene-pack-themes/liyue/) · [两轮 Skill 试做记录](docs/skill-trial.md)

<br clear="right">

## 安装景匣

| 平台 | 现在可以下载什么 |
| --- | --- |
| **Mac** | [1.11.0 正式版 · Apple 芯片](https://github.com/Phyll1s0/scene-pack/releases/download/macos-v1.11.0/ScenePack-macOS-1.11.0-arm64.zip) · [配套 Skill](https://github.com/Phyll1s0/scene-pack/releases/download/macos-v1.11.0/ScenePack-Skill-macOS-1.11.0.zip) · [SHA-256 校验值](https://github.com/Phyll1s0/scene-pack/releases/download/macos-v1.11.0/SHA256SUMS-macOS-1.11.0.txt) · [版本说明](https://github.com/Phyll1s0/scene-pack/releases/tag/macos-v1.11.0) |
| **Linux** | [实验分支和使用说明](https://github.com/Phyll1s0/scene-pack/tree/linux-unified-world) |
| **Windows** | 暂无公开安装包 |

在景匣 1.11.0 首页右下角点版本号，能核对应用和正在运行的桌面是否同版。点「检查 Mac 更新」才会连接 GitHub，按芯片类型查找正式版。检查不会安装软件，也不会切换主题。[下载旧版 1.10.3](https://github.com/Phyll1s0/scene-pack/releases/tag/v1.10.3)

需要 macOS 14 或更新版本。景匣用 `/usr/bin/python3` 读取主题，要求 Python 3.9 或更新版本。如果还没有 Xcode 命令行工具，先运行 `xcode-select --install` 并等安装完成。

解压应用，把 **景匣.app** 拖到「应用程序」后打开。这个版本只有本地签名，未经 Apple 公证。如果系统阻止打开，可以按下面的步骤从源码构建。使用主题无需安装 Skill。想让 Codex 帮你做主题，可以把 Skill 解压后的 `scene-pack` 文件夹放到 `~/.codex/skills/`。

### 从源码安装和升级

已经下载了上面的 `scene-pack-trial` 源码，可以在该目录运行 `bash install.sh`。首次从源码安装，运行下面的命令。

```sh
git clone --depth 1 --branch main https://github.com/Phyll1s0/scene-pack.git
cd scene-pack
bash install.sh
~/.local/bin/scenepack demo station
```

安装脚本把景匣放到「应用程序」，命令行放到 `~/.local/bin`。最后一行打开内置的车站预览。想让 Codex 帮你做主题，安装时用 `bash install.sh --with-skill`。只检查安装位置可以用 `bash install.sh --dry-run`。

从源码升级时，先退出景匣管理窗口，在原目录运行 `git pull --ff-only`，再执行原安装命令。1.11.0 起，运行 `~/.local/bin/scenepack version` 看安装版本，运行 `~/.local/bin/scenepack status` 看当前桌面回报的 `appVersion`。旧版 1.7.0 无法打开新版主题馆里的四时段场景。

## 换一套主题

1. 从主题馆下载一份 `.scenepack`，双击打开，无需解压。预览不改设置。点 **只收藏** 可以留到以后再启用。
2. 在 **随包启用** 里核对这次要改的项目，点 **一键启用**。也可以点 **自己选组件**，只换桌面、终端配色或一段动画。
3. 再导入一套。以后在首页点 **切换**，景匣会记住每套的选择、快捷位和时段偏好。

**想看石桥和开门？** 选[枫丹](https://phyll1s0.github.io/scene-pack-themes/fontaine/)或[璃月完整版](https://phyll1s0.github.io/scene-pack-themes/liyue/)。前者还带一张独立的 Google 背景。璃月原版没有视频，桌面素材与完整版相同。如果只想换桌面、访达、终端和已连接的应用配色，选「联动换装」就能保留当前视频。

| 在场景里 | 可以做什么 |
| --- | --- |
| `Esc` / `B` | 打开主菜单 / 查看全部应用 |
| `Tab` / `M` | 编辑快捷轮盘 / 打开地图 |
| `⌃⌥A` | 在其他应用里回到景匣，需保持景匣桌面运行 |

## 哪些会跟着换

| 位置 | 使用时需要知道的事 |
| --- | --- |
| 桌面和 Dock | 主题可以自带可点击物件、昼夜画面、菜单和图鉴。景匣桌面默认隐藏系统 Dock，保留 Mac 菜单栏。双向同步固定项和排序需另开。 |
| 访达和终端 | 访达可以用不同的浅色、深色背景。终端要开新窗口看效果。真实文件的图标和标签每次都要重新选范围。 |
| VS Code、Codex、Google | VS Code 可以写入配色。Codex 需连接或手动导入。Google 搜索和新标签页首次要在 Chrome 确认扩展。[连接步骤](docs/guide.md#应用配色) |
| 锁屏和解锁 | `lock` 在锁屏时循环，`entry` 在验证后播放一次。「随包启用」会保留包里缺少的影片。macOS 27 的动态锁屏会同时更换当前账户的墙纸。[支持范围](docs/guide.md#自动化与锁屏) |

开机解密、密码和 Touch ID 由 macOS 处理。景匣不会保存或代填密码。首次连接其他应用、加载浏览器扩展或更改部分系统设置时，仍需本人确认。

## 怎么关掉

首页点 **暂停外观**，稍后可以恢复联动。点 **恢复原貌** 会停用景匣效果和登录启动，保留主题包与编辑。要移除软件，点 **卸载景匣** 核对清单。浏览器里的扩展需要单独移除。[查看还原范围](docs/guide.md#撤销和卸载)

## 做自己的主题

先把一张横向 PNG 命名为 `day.png`，放进空文件夹。在景匣首页点 **做主题**，选中这个文件夹，就能存出第一份 `.scenepack`。以后可以加夜景、热点、图标或视频。只分享一组配色也行。

### 从一个能点的样例开始

在前面下载的源码目录里运行下面的命令。只想做主题时，无需安装景匣。

```sh
tool=skills/scene-pack/scripts/scene.py
python3 "$tool" init 小屋 --world
python3 "$tool" make 小屋 小屋.scenepack
python3 "$tool" inspect 小屋.scenepack
python3 "$tool" preview 小屋.scenepack 小屋预览 --trial
open 小屋预览/zones.html
```

![同一张场景里的物件范围和实际按钮位置，右边可以改动作或坐标](docs/creator/hotspots.webp)

换掉四张底图，在 `zones.html` 拖框选物件。导出 `zones.json` 放回素材目录，用新名字重新打包和出图。要交给朋友试点，可以把预览目录中的 `ScenePack-Trial.zip` 发给对方。里面含主题画面，分享前记得检查素材。

- **只想换背景和可点击物件**，第一行创作命令用 `init 小屋 --world --minimal`，保留 Mac 应用原图标，略去应用配色和装饰图。
- **想知道两份包差在哪**，运行 `python3 "$tool" inspect 新.scenepack --against 旧.scenepack`。可以看到哪些组件多了、少了，哪些文件内容有变化。
- **给 Codex 用这版 Skill**，运行 `bash pack/build.sh --skill-only ./skill-out`。解压生成的 `scene-pack.zip`，把完整的 `scene-pack` 文件夹放在 `~/.codex/skills/` 下。已有同名版本时先备份。

[四时段创作和出图](skills/scene-pack/references/first-world.md) · [素材怎么放](skills/scene-pack/references/guide.md) · [自定义菜单和图鉴](skills/scene-pack/references/worlds.md) · [创作 Skill](skills/scene-pack/) · [投稿到主题馆](https://github.com/Phyll1s0/scene-pack-themes/blob/main/CONTRIBUTING.md)

## 开发

[目录和构建](docs/development.md) · [分平台打包](docs/development.md#分平台打包) · [主题包格式](skills/scene-pack/references/format.md) · [Mac 与 Linux 的兼容范围](docs/mac-worlds.md) · [Linux 实验分支](https://github.com/Phyll1s0/scene-pack/tree/linux-unified-world)

主分支是 Mac 版。支持 v1–v4 主题，可以在图鉴里预览部分 v5 布局。示例和主题馆的下载包分开维护。

[MIT 许可](LICENSE)适用于本项目可授权的代码、文档和原创素材。游戏同人主题及第三方素材另有[使用说明](https://github.com/Phyll1s0/scene-pack-themes/blob/main/NOTICE.md)。
