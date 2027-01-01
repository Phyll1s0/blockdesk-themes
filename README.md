# <img src="docs/scene-icon.png" width="46" alt=""> 景匣 ScenePack

> 使用 Windows？见 [Windows x64 版](windows/README.md)。可以把互动场景放在普通窗口下方，点画面里的物件启动应用，按 `B` 打开图鉴。下面的安装包和安装脚本适用于 Mac。

把 Mac 桌面变成能点的场景。在璃月港点船打开浏览器，按 `B` 翻应用图鉴。换到星港总站，同一个键会打开车站的应用仓库。

[在线逛主题馆](https://phyll1s0.github.io/scene-pack-themes/) · [安装景匣](#安装景匣) · [看 25 秒演示](demo/channel/screens/preview.mp4) · [自己做主题](#做自己的主题) · [使用指南](docs/guide.md)

| [璃月 · 千帆归港](https://phyll1s0.github.io/scene-pack-themes/liyue/) | [七号线 · 星港总站](https://phyll1s0.github.io/scene-pack-themes/starport/) |
| --- | --- |
| [![璃月港的黄昏，红帆、灯笼和应用快捷栏](https://phyll1s0.github.io/scene-pack-themes/images/liyue/dusk-scene.webp)](https://phyll1s0.github.io/scene-pack-themes/liyue/) | [![星港总站的黄昏，橙色列车和频道菜单入口](demo/channel/screens/station-dusk-scene.webp)](https://phyll1s0.github.io/scene-pack-themes/starport/) |

点图在浏览器里试菜单、地图和轮盘。预览用的是示例应用，不会更改你的电脑。

## 安装景匣

[下载 1.10.3 · Apple 芯片版](https://github.com/Phyll1s0/scene-pack/releases/download/v1.10.3/ScenePack-Mac-arm64.zip) · [创作 Skill](https://github.com/Phyll1s0/scene-pack/releases/download/v1.10.3/scene-pack.zip) · [SHA-256 校验值](https://github.com/Phyll1s0/scene-pack/releases/download/v1.10.3/SHA256SUMS) · [版本说明](https://github.com/Phyll1s0/scene-pack/releases/tag/v1.10.3)

需要 macOS 14 或更新版本。景匣用 `/usr/bin/python3` 读取主题，要求 Python 3.9 或更新版本。如果还没有 Xcode 命令行工具，先运行 `xcode-select --install` 并等安装完成。

解压应用，把 **景匣.app** 拖到「应用程序」后打开。这个版本只有本地签名，未经 Apple 公证。如果系统阻止打开，可以按下面的步骤从源码构建。使用主题无需安装 Skill。想让 Codex 帮你做主题，可以把 Skill 解压后的 `scene-pack` 文件夹放到 `~/.codex/skills/`。

### 从源码安装和升级

```sh
git clone --depth 1 --branch main https://github.com/Phyll1s0/scene-pack.git
cd scene-pack
bash install.sh
~/.local/bin/scenepack demo station
```

安装脚本把景匣放到「应用程序」，命令行放到 `~/.local/bin`。最后一行打开内置的车站预览。想让 Codex 帮你做主题，安装时用 `bash install.sh --with-skill`。只检查安装位置可以用 `bash install.sh --dry-run`。

从源码升级时，先退出景匣管理窗口，在原目录运行 `git pull --ff-only`，再执行原安装命令。旧版 1.7.0 无法打开新版主题馆里的四时段场景。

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

[素材怎么放](skills/scene-pack/references/guide.md) · [自定义菜单和图鉴](skills/scene-pack/references/worlds.md) · [创作 Skill](skills/scene-pack/) · [投稿到主题馆](https://github.com/Phyll1s0/scene-pack-themes/blob/main/CONTRIBUTING.md)

## 开发

[目录和构建](docs/development.md) · [主题包格式](skills/scene-pack/references/format.md) · [Mac 与 Linux 的兼容范围](docs/mac-worlds.md) · [Linux 实验分支](https://github.com/Phyll1s0/scene-pack/tree/linux-unified-world)

主分支是 Mac 版。支持 v1–v4 主题，可以在图鉴里预览部分 v5 布局。示例和主题馆的下载包分开维护。

[MIT 许可](LICENSE)适用于本项目可授权的代码、文档和原创素材。游戏同人主题及第三方素材另有[使用说明](https://github.com/Phyll1s0/scene-pack-themes/blob/main/NOTICE.md)。
