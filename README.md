# 景匣 ScenePack

> **统一 Linux 实验分支**：[Linux 使用说明](linux/README.md) · [原生探索模式](linux/EXPLORER.md) · [World Session](linux/WORLD_SESSION.md) · [SkinPack Next](docs/SKINPACK-NEXT.md) · [v5 Layout](docs/skinpack-v5.md)。保留独立 Wayland 桌面与受控应用配色，在图鉴、轮盘、地图和场景上与 Mac 1.9 共用经校验的数据。

**Mac 1.9.0 开发分支**　[从源码安装](#安装景匣)后，点首页的「应用图鉴」。支持 v1 到 v4 主题和 v5 布局的交互预览。下方 1.7 下载包没有图鉴，也不能读取 v4 或 v5 外层。

想开门就看到场景，点图鉴上方的主题名，勾选 **这套主题先进入场景**。点画面里的物件就能打开应用。关掉或最小化最后一个窗口，会回到原来的场景。主动切去别的软件时，景匣会留在后台。这个行为可以按主题单独关闭。

在场景里按 **B** 打开全部应用。默认先排八个快捷位，再排正在运行的应用，其余按名称排。换个排序，这套主题会记住。按 **Esc** 回场景，再按一次展开主菜单。点铅笔调界面大小。主题作者也可以把画面里的一位向导设为[主菜单的入口](skills/scene-pack/references/worlds.md#给主菜单换一张近景)。

按 **Tab** 打开轮盘。点空格里的「＋」，搜到应用后点一下就保存。右键已有图标可以替换、交换或清空这一格。按 **M** 看地图，工作时按 **⌃⌥A** 随时回来。[查看操作和设计参考](docs/mac-game-ui.md)

想把四个常用应用留在右边，点主题名，勾选 **在其他应用右侧保留常用栏**。上面的箭头回到场景，下面的箭头收起。底部 Dock 如果也想跟着 Mac 排列，在景匣菜单的「Dock 与显示器」里开启双向同步。之后固定、移除和拖动也会更新 Mac。[查看右侧常用栏与退出行为](docs/mac-worlds.md#右侧常用栏和底部-dock)

换主题前，点主菜单里的 **主题组件**。这里能看到包里有哪些内容。「仅换桌面」会更新景匣桌面、图鉴和包内主题栏。要一起换访达、终端或锁屏，点「选择组件」。保存过这些选择后，下次可以在这里按上次选择启用。文件外观每次都要自己选目标。

试试 [方块原野](examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack)、[轨道天文台](examples/original-worlds/orbit/orbit-v4.scenepack)、[纸间花园](examples/original-worlds/garden/garden-v4.scenepack) 和 [黄铜工坊](examples/original-worlds/atelier/atelier-v4.scenepack)。这四个示例随应用安装。[怎样画自己的图鉴](skills/scene-pack/references/worlds.md) · [Linux 和 Mac 各能换到哪一步](docs/mac-worlds.md)

[下载景匣 1.7.0 · Apple 芯片](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/ScenePack-Mac-arm64.zip) · [试用潮汐电台](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio.scenepack) · [离线演示](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio.html) · [下载创作 Skill](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/scene-pack.zip)

景匣让你在 Mac 上做一套自己的桌面。试试「潮汐电台」。桌面上沿有一条淡淡的电台波形，Dock 里有一座小灯塔，点它就回到桌面。换成水城，波形可以变成桥拱，灯塔可以换成提灯。

![潮汐电台夜景，顶部是海岸和波形，底部是带刻度的 Dock 和独立设计的应用图标](docs/tidal-dock.png)

**只做一个按钮也行。** 一份 `.scenepack` 可以只有一个图标、一组配色，或一整套桌面。打开先看预览，没选的项目默认保持原样。想关掉景匣的效果，点首页的 **恢复原貌**。主题和编辑都留着。

[安装](#安装景匣) · [切换](#切换主题) · [自己做](#做自己的主题) · [应用配色](#应用配色) · [锁屏与解锁](#自动化与锁屏) · [分享](#分享主题) · [还原和卸载](#撤销和卸载)

## 安装景匣

需要 macOS 14 或更新版本、Xcode 命令行工具及 Python 3.9 或更新版本。缺少命令行工具时运行 `xcode-select --install`。发布包在 Apple 芯片的 Mac 上构建，使用本地签名，尚未经过 Apple 公证。

**用下载包**　解压后将 `景匣.app` 拖到「应用程序」。桌面、主题库和编辑器都在这一个应用里。如果 macOS 拦截了下载的应用，可以从源码编译。

**从源码安装**　以下命令安装 Mac 1.9.0 开发版，然后打开应用图鉴。

```sh
git clone --depth 1 --branch feat/mac-world-inventory https://github.com/Phyll1s0/scene-pack.git
cd scene-pack
bash install.sh --with-skill
~/.local/bin/scenepack inventory
```

- 不用 Codex 时可以省去 `--with-skill`。只看安装位置用 `bash install.sh --dry-run`。请用普通账户安装。
- 源码升级先退出景匣管理窗口，在同一个目录执行 `git pull --ff-only`，再跑原安装命令。需要换应用时，安装器会核验旧版、将它移到废纸篓，并重启原本正在运行的桌面。
- 只想看看效果，可以下载[离线演示页](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio.html)。在浏览器打开，点「预览解锁动画」，再试试白天、夜晚、访达和终端。所有操作留在演示页内。

## 切换主题

![景匣首页，可以做主题、打开主题包、恢复原貌和管理本机主题](docs/home.png)

1. 双击 `.scenepack`，或将它拖进景匣。点每个组件看预览。点「只收藏」会在主题库留一份副本，电脑上的外观保持原样。
2. 想从一整套桌面换到另一套，又想保留锁屏和开门，选 **联动换装**。看过勾选项后点右下角的「联动换装」。[千帆归港示例](examples/liyue/)把这个选项写进了主题包，打开就能看到四个时段的预览。
3. 另一套主题也这样应用一次。以后点首页卡片的 **切换**，或者在场景里点主题名，选 **切换到…**。下面的「仅预览」可以试用，不落地。各套主题分开记住快捷位、排序和时段偏好。

| 想做什么 | 选哪一项 | 这次没选的效果 |
| --- | --- | --- |
| 单换一张图或一项配色 | 只改所选 | 保留 |
| 换桌面、上下栏、访达背景、终端与已接入的应用配色 | 联动换装 | 收起旧主题受管的图层、访达背景、终端和配色。保留锁屏、屏保、登录、开门和个人文件 |
| 连包内开门片段、系统墙纸也要恢复 | 含系统还原 | 另行核对并恢复未选的受管解锁片段与系统墙纸 |

联动只跟随本机确认过、仍在使用的配色。第一次接入软件，在「应用配色」里选它。部分软件需要先在软件里启用主题或扩展。[各应用怎么生效](#应用配色)。终端在新窗口里看到变化。个人文件的图标和标签每次另选范围。景匣桌面默认隐藏系统 Dock，保留 Mac 菜单栏。

取消「桌面」时会一起取消配套的上下栏。想把一套新图案单独用在当前桌面上，直接勾回「桌面上沿与 Dock」。可以试试[枫丹的蓝金拱桥和提灯](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Fontaine-Bars.scenepack)或[潮汐电台的灯塔和波形](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio-Bars.scenepack)。这两个包都只带上下栏。

## 做自己的主题

建一个文件夹，名字就用主题名。放进一张横向 PNG，改名为 `day.png`。在景匣首页点 **[做主题](docs/creator.png)**，选这个文件夹，保存为 `.scenepack`。你可以先做好一个部分，以后再加。

| 想改哪里 | 素材文件夹里放什么 |
| --- | --- |
| 桌面、灯光、可点击物件 | `day.png`，可加同机位的 `night.png`、`zones.json`、`appearance.json` |
| 桌面上沿、Dock 和应用图标 | 任一 `bar-位置.png`，比如 `bar-top.png`、`bar-home-dark.png` |
| 访达窗口背景 | `finder.png`，可配 `finder-dark.png` |
| 文件、文件夹和标签 | `icon-folder.png`、`icon-pdf.png` 等。要生成图标或写标签可以用 `items.json` |
| 终端 | `terminal.png` |
| Chrome 主题和新标签页 | `chrome.png`，可再加 `chrome-2.png` 和 `chrome-3.png` |
| 常用软件的日夜配色 | `palette.json` |
| 按锁屏键时循环 | `lock.mov` 或 `lock.mp4` |
| 验证通过后播放一次 | `entry.mov` 或 `entry.mp4` |

每行都可省略。素材文件名是给「做主题」和 `make` 用的。包内目录、清单和校验信息由景匣生成。要查尺寸、时长和命名，打开[创作指南](skills/scene-pack/references/guide.md)，或运行 `~/.local/bin/scenepack guide`。

### 编辑桌面

点「编辑桌面」调动效、热点、颜色和上下栏。还没启用时，在包的「桌面」页点「编辑这套桌面」就能先调。拖动热点到灯、书或窗户上，再点「测试点击」。预览会告诉你点击时的动作，不会打开应用。

![在海湾里移动热点，右侧可以修改动作、位置和范围](docs/hotspots.png)

景匣按原始桌面文件记住设置。枫丹可以跟着系统切换昼夜、播放气泡，电台可以固定在夜晚、播放星光。两套桌面各自保存。动效暂停时可以运行 `~/.local/bin/scenepack status` 看原因。低电量、减弱动态效果、过热或桌面被完全遮住都会影响播放。

### 让上下栏和画面配成一套

打开 **调整主题 → 上下栏图案**。想改当前桌面，也可以从[编辑桌面 → 上下栏](docs/desk-art.png)点「编辑这组图案」。点选上沿淡纹、菜单徽记、按钮或应用，换成自己画的透明 PNG。夜图可以单独放，没放的地方沿用日图。

![上下栏图案编辑器，左侧预览海湾，右侧可以逐个替换横幅、徽记与按钮](docs/artwork.png)

- `bar-top.png` 用透明底，图案放在上半部。它会在系统菜单栏下方淡入壁纸。`bar-mark.png` 是菜单栏里的景匣徽记，按 18 点大小检查轮廓。
- Dock 横幅两端放装饰，中间留一段能延长的纹理。用「两端保护」保留转角，切换精简、常用和放满三种长度，看宽窄变化。
- 有 23 个常用位置可分别画日夜图。少数常用应用可以专门画，其他软件用统一底座，保留原来的图标。还可以按应用单独指定最多 24 张图片，日夜图分别计数。
- 图标只在景匣 Dock 里显示。应用程序本身、启动方式和系统图标都不变。详见[位置和尺寸](skills/scene-pack/references/artwork.md)。

### 访达里的文件和文件夹

访达窗口能随系统明暗切换背景。浅色下给黑色文件名留浅底，深色下给白字留深底。只有一张背景时，景匣会调整色调。窗口背景在本次登录期间生效。

![一套主题中的文件夹、笔记、图像、PDF 等图标和标签](docs/file-icons.png)

想连文件图标一起改，在 **调整主题 → 文件图标与标签** 选文件类型。14 类里只选需要的几类，可以画自己的图、借用主题色，也可以只加标签。文件图标本身是静态的，建议在两种背景下都看一遍。

应用时先选一个本机文件夹，只检查第一层。核对文件名、图标和标签，再决定改哪几项。每批最多修改 100 项。主题包不保存你的目录和文件名。详见[访达规则和还原](skills/scene-pack/references/items.md)。

## 应用配色

打开主题，点「应用配色」。先从画面取色，再看浅色和深色下的文字。只想让代码区更暗，就在「代码」里改底色。其他窗口继续用通用颜色。

![应用配色编辑器，可以选择通用外观、代码、终端或阅读，预览浅色和深色](docs/app-colors.png)

| 软件 | 怎么用 |
| --- | --- |
| VS Code、Cursor 等 | 选应用和明暗模式，景匣写入可撤销的配色。已有自定义颜色优先。 |
| Codex 桌面端 | 在「更多 → 应用连接」设置跟随。需要允许景匣控制应用。识别不到外观设置时可以手动导入配色文本。 |
| Google 搜索 | 首次在 Chrome 加载景匣的本地同步扩展。之后换主题时选 Google，回到搜索标签页即可读取新颜色。[设置步骤](docs/chrome.md) |
| Slack | 复制日夜配色，在 Slack 里导入。 |
| 其他聊天软件和普通窗口 | 可选前台窗口描边。景匣只给窗口外缘上色，聊天内容和气泡保持原样。 |

适配代码留在景匣里。包内只写日夜色板和需要单独调的几种用途。接收者自己选软件。[查看各应用能改到哪一步](skills/scene-pack/references/applications.md)

## 自动化与锁屏

| 时机 | 播放什么 |
| --- | --- |
| 按锁屏键 | `lock` 循环播放一段无声风景。macOS 27 会同时更换当前账户的系统墙纸，原有空闲屏保和计时保留。 |
| 密码或 Touch ID 验证通过 | `entry` 播一次 0.5 到 6 秒的无声短片，再回到桌面。 |
| 开机登录成功后 | 可以勾选「登录后也播放解锁片段」，复用同一段。接收者还需自己开启登录启动。 |

打开 **自动化与锁屏** 可以选择本机视频、预览解锁动画，或开启「登录后自动启动」。系统认证期间的画面仍由 Mac 显示。登录项、锁屏姓名和头像、密码验证、空闲时间都不会写进主题包。

动态锁屏在 macOS 27.3 上做过实机验证。系统航拍目录没有公开格式，升级后可能需要重新设置。解锁片段需保持景匣桌面运行，省电或减弱动态效果时可能跳过。[视频要求与适用版本](skills/scene-pack/references/login.md) · [单独调整本机锁屏](pack/README.md#按锁屏键就播放)

景匣不接收、保存或代填 Mac 密码。预览和收藏不需要管理员密码。Chrome 扩展、控制其他应用和部分系统设置由对应软件或 macOS 分别确认。使用本地签名的应用升级后，系统可能会再次询问。[Apple 权限说明](https://support.apple.com/zh-cn/guide/security/secddd1d86a6/web)

## 分享主题

点 **另存主题**。有锁屏视频时默认选「原画短片」，保留开头约 15 秒。也能改成 5、10 或 30 秒。景匣直接复制压缩帧并核对结果，原片较短就整段保留。图片和解锁片段保持原样。剪短后先播放两遍，看看开头和结尾能否接上。

![另存主题，可分别更换两段视频并选择保留时长](docs/share.png)

| 试用包 | 大小 | 包含的内容 |
| --- | ---: | --- |
| [潮汐电台 · 完整主题](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio.scenepack) | 15.11 MB | 九个组件，含 10 秒锁屏和 2.75 秒解锁动画 |
| [潮汐电台 · 不含视频](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio-Lite.scenepack) | 11.04 MB | 其他七个组件，图片原样保留 |
| [潮汐电台 · 上下栏](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio-Bars.scenepack) | 1.78 MB | 灯塔、波形、应用图标与交互图案 |
| [枫丹 · 上下栏](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Fontaine-Bars.scenepack) | 1.79 MB | 蓝金拱桥、提灯和水城纹饰 |
| [潮汐电台 · 配色](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Tidal-Radio-Colors.scenepack) | 1,313 字节 | 海水青、灯塔橙和各用途的局部调整 |
| [枫丹 · 配色](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Fontaine-Colors.scenepack) | 1,631 字节 | 水城的日夜配色 |

勾选「带上本机的热点、动效和上下栏图案」会把本机保存的编辑也装进副本，同位置的图优先用本机版本。分享前请核对预览和素材的使用范围。[枫丹本机示例](examples/fontaine/README.md)里的游戏画面和视频需自备。

## 撤销和卸载

- 想暂时回到普通桌面，点首页 **暂停外观**。桌面、Dock、访达背景、终端和受管配色会暂停。登录项、锁屏、屏保和开门偏好保留，桌面暂停期间不播放开门。点 **恢复联动** 或主题卡片上的 **切换** 回来。
- 想回到原来的 Mac，点首页 **恢复原貌**。景匣会停止桌面和登录启动、恢复系统 Dock 的显示设置，并逐项检查已应用的效果。通过双向同步主动整理的固定项会保留。点「详情」查看保留项与冲突。原主题、视频和编辑都会保留。
- 只想退回上一次，点「撤销最近一次」。如果只想暂时停掉桌面，在「更多」里选「仅停止桌面」。
- 想移除应用，先在 Chrome 里移除扩展并切回原主题，再选「更多 → 卸载景匣」查看清单。自己手动导入到其他软件的外观也请在原软件切回。安装器能核验的文件会移到废纸篓，自备素材和后来改过的文件会保留。

```sh
~/.local/bin/scenepack off --dry-run
~/.local/bin/scenepack off
~/.local/bin/scenepack uninstall --dry-run
```

## 构建与检查

景匣 1.8 读取 v1 到 v4。v4 在原底包之外增加分时背景、组件样式和图鉴图案，仍使用 `.scenepack` 后缀。包内用 ZIP 存放素材、JSON 清单和校验信息。校验能发现损坏，无法证明作者身份。只打开可信来源的文件。包内不能携带安装命令或可执行脚本。

```sh
bash pack/build.sh .build/importer
python3 -B demo/build_preview.py .build/Tidal-Radio.html
export SCENEPACK_TEST_MOV="$PWD/demo/art/lock.mov"
export SCENEPACK_TEST_SKILL="$PWD/.build/importer/scene-pack"
export BLOCKDESK_ENGINE="$PWD/.build/importer/景匣.app/Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop"
python3 -B -m unittest discover -s tests -p 'scene_*.py'
python3 -B -m unittest discover -s tests -p 'chrome*.py'
bash tests/app_studio.sh .build/importer/景匣.app
bash tests/connections.sh
bash tests/studio.sh
bash tests/header.sh
```

构建请使用新目录。应用界面测试会复制应用，给测试版与桌面组件单独的偏好设置标识。连接测试需要 Node.js，使用本地样本。安装 Python 的 `jsonschema` 后，测试还会检查格式定义、两套示例和不合规输入。想继续了解实现，可看[设计参考与实测](docs/research.md)、[导入器说明](pack/README.md)、[创作 Skill](skills/scene-pack/SKILL.md)、[包格式](skills/scene-pack/references/format.md)、[清单 Schema](skills/scene-pack/references/manifest.schema.json)以及[图案绘制源码](examples/BarArtwork.swift)。

[MIT 许可](LICENSE)适用于本项目可授权的代码、文档和原创素材。第三方角色、商标和应用图标归各自权利人所有。项目与相关游戏官方无关联。
