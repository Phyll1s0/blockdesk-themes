# 景匣 ScenePack

[下载景匣 1.6.0 · Apple 芯片](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/ScenePack-Mac-arm64.zip) · [创作 Skill](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/scene-pack.zip) · [潮汐电台主题包](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Tidal-Radio.scenepack) · [离线演示](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Tidal-Radio.html)

把一张海湾夜景放到桌面，点灯塔打开终端，再把海水的青色用到编辑器和聊天窗口。景匣会记住每套主题上次选了什么。想换一套，点卡片上的「启用」。想回到原来的 Mac，点右上角的「恢复原貌」。

![景匣首页，打开主题包、恢复原貌和我的主题](docs/home.png)

[安装景匣](#安装景匣) · [切换主题](#切换主题) · [应用配色](#应用配色) · [分享主题](#分享主题) · [编辑桌面](#编辑桌面) · [自动化与锁屏](#自动化与锁屏) · [撤销和卸载](#撤销和卸载)

## 先试试潮汐电台

下载上面的离线演示，双击 `Tidal-Radio.html`。也可以[下载源码](https://github.com/Phyll1s0/scene-pack/archive/refs/heads/main.zip)，解压后打开 `demo/index.html`。点海边小屋打开访达，点灯塔看终端，点天线看浏览器。按 **D** 切换白天和夜晚，按 **A** 对比纯色背景。点底部的「配色」，看看同一套颜色在聊天、代码和阅读里有什么区别。网页用的是示例数据，不会更改这台 Mac。离线演示里还能直接下载配色包。

![潮汐电台，极光映在海面，灯塔的光束扫过海湾](docs/tidal-radio.gif)

## 安装景匣

需要 macOS 14 或更新版本、Xcode 命令行工具和 Python 3.9 以上版本。缺少命令行工具时先运行 `xcode-select --install`。项目在 Apple 芯片的 Mac 上测试，使用本地签名，尚未经过 Apple 公证。

**下载应用**　解压后把 `景匣.app` 放进「应用程序」。打开景匣即可预览内置主题，不用再装第二个桌面应用。如果 macOS 阻止打开，可以用下面的命令在本机编译。

**从源码安装**　下面的命令还会安装 `scenepack` 命令行工具，并登记卸载时需要检查的文件。升级时请继续使用原来的安装方式。

```sh
git clone --depth 1 https://github.com/Phyll1s0/scene-pack.git
cd scene-pack
bash install.sh
~/.local/bin/scenepack demo
```

最后一行打开潮汐电台的预览。右上角的日月按钮只切换预览。选好要改的项目，再点「应用所选」。景匣自带桌面和 Dock，平时打开「应用程序」里的「景匣」就行。

- 想让 Codex 帮你做主题，安装命令改用 `bash install.sh --with-skill`。
- 想先看安装位置，运行 `bash install.sh --dry-run`。请使用普通账户。
- 升级时在仓库目录执行 `git pull --ff-only`，再运行原安装命令。安装器会编译并核对文件。已登记且内容相同的组件留在原位。只更新 Skill 或命令行时，景匣和桌面可以继续运行。
- 如果应用本身有变化，请先退出景匣主窗口。安装器会把核验通过的旧版应用移至废纸篓。如果旧版湖畔工坊开启了登录启动，请先关掉该项。

## 切换主题

1. 双击 `.scenepack` 或拖到景匣里。先看效果。点「只收藏」会保存一份本机副本，桌面保持原样。
2. 勾选要用的组件。选了桌面才会看到两种切换方式。**只改所选** 会留下其他效果。**切换整套** 会在新主题应用成功后，收起旧主题中这次没选的访达、终端、应用配色和系统墙纸效果。
3. 点「应用所选」。景匣会记住这次的组件和软件，下次在「我的主题」点 **启用** 就能沿用。想改选择就点封面。

**用完了，点首页右上角的「恢复原貌」。** 景匣会关闭自己的桌面和登录启动，恢复系统 Dock，逐项检查访达、终端、应用配色、解锁动画、墙纸和独立屏保。主题、视频和编辑记录都会保留。点「详情」看哪些已经恢复、哪些需要自己处理。锁屏姓名、密码验证和屏保时间保持原样。

在 Chrome 里启用的扩展和主题，以及自己粘贴到 Codex、Slack 的配色，需要在原软件里切回。景匣不会接管这些软件的账户或修改浏览器内部文件。

## 应用配色

打开一套主题，点「应用配色」。先试试 **从画面取色**，再切换浅色和深色。点色块改颜色，点色号复制。想让代码窗口再暗一点，就在「代码」里改底色，聊天和阅读还能沿用原来的颜色。

![应用配色，可以切换日夜、预览窗口描边并选择要改的软件](docs/app-colors.png)

| 想改哪里 | 在景匣里怎么做 |
| --- | --- |
| 微信、飞书等普通窗口 | 勾选「窗口描边」，给前台窗口加一圈主题色。随景匣桌面运行，贴边或全屏时隐藏。聊天气泡、消息内容保持原样。 |
| VS Code、Cursor、Windsurf、VSCodium、Antigravity | 单独勾选要改的编辑器，选明暗模式。景匣只添加缺少的配色，保留已有设置和注释。切换明暗需要重新应用。 |
| Codex、Slack | 点「复制浅色」或「复制深色」，在对应软件的外观设置中导入。建议先保存自己的配色。 |
| iTerm2、Typora、Ghostty、Zed | 在「本机应用」勾选后，景匣生成两套主题文件。在对应应用里选择 ScenePack Light 或 Dark。 |
| Obsidian、其他自定义工具 | 可以导出 Obsidian 片段，或用「通用色板」生成 CSS 变量和 JSON 文件。 |

点「查看路径」可以核对写入位置。回到预览后点「应用所选」才会写入。手动复制配色只会更新剪贴板。详见[每个应用怎么用](skills/scene-pack/references/applications.md)。

## 分享主题

打开主题包，点「另存主题」。文件会保存在你选的位置。接收者在自己的景匣里决定要适配哪些软件。下面三份文件来自同一个潮汐电台主题。

| 下载示例 | 大小 | 带走什么 |
| --- | ---: | --- |
| [只分享配色](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Tidal-Radio-Colors.scenepack) | 1,313 字节 | 日夜色板和代码、终端、阅读的局部调整 |
| [日常分享](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Tidal-Radio-Lite.scenepack) | 9.26 MB | 配色、桌面、访达、终端和 Chrome 的图片与设置 |
| [完整主题](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Tidal-Radio.scenepack) | 11.24 MB | 再加上包内的无声锁屏视频 |

另存时可以勾选带上本机保存的热点、动效和 Dock 编辑。想让整套颜色更统一，还可以勾选让桌面、终端和 Chrome 沿用深色色板。这两个选项默认关闭。

![另存主题，可选只分享配色、日常分享或完整主题](docs/share.png)

景匣 1.6 可以直接打开 v1 旧包。用「另存主题」升级成 v2，文件后缀仍是 `.scenepack`。新包需要景匣 1.6 或更新版本。软件适配代码、个人应用列表和授权记录都留在本机。另存前请检查素材是否适合分享。

## 编辑桌面

首页点 **编辑桌面** 就能改当前主题。还没决定要不要换？打开主题包，选「桌面与 Dock → 编辑这套桌面」，先调好再导入。

**热点** 决定点哪里、会发生什么。拖动方框换位置，拖四角调大小。方向键可以微调，按住 Option 改大小。选「本机裁切」检查屏幕边缘，再点「测试点击」试一下。预览只显示动作，不会打开应用。两个框挤在一起时，先移开标红的地方再保存。

![在海湾图上拖动访达热点，右侧可以修改动作、位置和大小](docs/hotspots.png)

| 动效 | 外观 |
| --- | --- |
| ![选择夜景和星光，调整密度和速度](docs/tuning.png) | ![在顶栏和 Dock 上预览主题配色](docs/appearance.png) |
| 试试「水光」和「星夜」，选白天、夜晚或跟随系统，再调速度、密度、涟漪和灯光。 | 用取色器或色值调整五种颜色，检查文字对比度，再选 Dock 的材质和图标大小。 |

**每套桌面单独记住改动。** 枫丹可以是 135% 密度、85% 速度的气泡，潮汐电台可以是慢慢飘的星光。点「保存并应用」更新当前桌面。选「保存到此主题」只记住这套桌面的设置，等你导入再用。取消会放弃草稿，恢复默认后也可以先撤销。

景匣按原始桌面文件的内容区分主题。同名但素材不同的桌面各存一份，完全相同的文件换个位置仍共用设置。升级时，旧版动效只沿用到当前桌面。原主题包一直保留。想带走改好的桌面，点「导出桌面包」另存一份，只包含桌面原图、热点、动效和外观。

桌面静止时先看首页的播放状态。低电量模式、减少动态效果、过热或桌面完全被遮挡都可能暂停动画。命令行也可以查看状态和修改参数，没写的参数保持原值。

```sh
~/.local/bin/scenepack status
~/.local/bin/scenepack tune --look auto --style bubbles --density 1.35 --speed 0.85
~/.local/bin/scenepack tune --look night --style stars --ripple on --glow on
```

### 访达也分白天和夜晚

| 浅色模式 | 深色模式 |
| --- | --- |
| ![浅色访达，深色文件名](docs/finder-day.png) | ![深色访达，浅色文件名](docs/finder-night.png) |

访达跟随 **系统外观**。新包可以放两张背景，让浅色模式下的黑字和深色模式下的白字都清楚。旧包只有一张图时，景匣会调整色调和透明度。背景只在本次登录期间运行。

## 自动化与锁屏

**按一下锁屏键，就能看见你的视频。** 在 macOS 27 上，打开「自动化与锁屏」，点「选择」，挑一段无声的横向 MOV 或 MP4。也可以点首页的「潮汐电台」，只勾选「锁屏动画」再导入。等景匣显示「已加载」，用平常的锁屏键试一下。

- 一次可以加三段。点缩略图换片，点「恢复原墙纸」换回去。景匣用当前账户的系统墙纸播放视频，退出景匣后也能看到它。原有独立屏保和计时保持不变。
- 想让门在解锁时打开，先点 **解锁开门 → 预览**。打开开关后，系统验证通过，门就会打开，露出原来的窗口。内置动画约 1.5 秒。请保持桌面和动态效果开启。
- **用自己的录屏开门**　在「锁屏动画」选好一张，再点「解锁开门」旁的「选视频」。拖进本机的横向 MOV 或 MP4，调起点和时长，点「播放片段」。满意后点「保存片段」，回到上一页点「预览」看全屏效果。
- 每张锁屏可以配一段 0.5 到 6 秒的视频。比如白天配日光下开门的片段，夜晚配星空下的片段。换回同一张锁屏时，之前选的片段也会回来。只在本机保存无声副本，不写入主题包。想换回内置效果，点「编辑视频 → 恢复内置开门」。
- 两项都不需要管理员密码、辅助功能或录屏权限。内置转场使用锁屏缩略图，自选片段从你选的起点播放。两者都可能与锁屏的最后一帧有出入。已在 macOS 27.3 测过按键锁屏和解锁开门。系统航拍目录没有公开格式，升级后可能需要重设。[查看限制和命令行用法](pack/README.md#按锁屏键就播放)

![解锁效果示意，海湾上的双扇门打开，露出夜晚的灯塔](docs/unlock-gate.gif)

**想让桌面每次登录都回来？** 在景匣首页点「自动化与锁屏」，开启 **登录后自动启动**。下次登录 Mac，景匣会载入上次使用的桌面和 Dock，管理窗口保持关闭。若显示「等待 macOS 确认」，点「去确认」，在系统设置里允许景匣桌面，回到景匣核对开关。

关闭这个开关只影响以后的登录。想现在就恢复系统 Dock，点「更多 → 仅停止桌面」。这个开关和桌面菜单共用同一个登录项。换主题不会改变你的选择。

**装主题要输 Mac 密码吗？** 在 macOS 27 上播放桌面、切换锁屏动画和解锁开门都不需要管理员密码或完全磁盘访问。选中桌面后按导入提示确认，景匣可以自动启动桌面、载入它的设置。运行时默认隐藏系统 Dock。

景匣不会保存或代填 Mac 密码。[控制其他应用和访问磁盘分别由 macOS 授权](https://support.apple.com/zh-cn/guide/security/secddd1d86a6/web)。想少开权限，可以把 Chrome 组件手动拖进扩展页，锁屏上的姓名和头像也可以自己切换。景匣当前使用本地临时签名，更新应用后，系统可能需要你再次确认。[了解 macOS 如何识别更新后的应用](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/)

在 macOS 27 上，打开首页的 **自动化与锁屏**，可以核对、隐藏或恢复锁屏上的姓名和头像。这个开关会影响整台 Mac，和主题分开。景匣会打开「系统设置 → 锁屏」。你可以自己切换「显示用户名和照片」，也可以授权景匣协助操作。系统要求验证时，请在系统弹窗里使用 Touch ID 或输入密码。

切换主题、导出和卸载都不会改动这个选择。它也不会更改账户照片、用户列表或密码验证方式。

| 项目 | 导入后在哪里看 |
| --- | --- |
| 终端 | 打开新窗口查看背景和文字配色。已有会话保持原样。 |
| Chrome | 在首页点「Chrome 外观」。[安装助手](docs/chrome.md)分开处理标签栏、新标签页和 Google 外观。授权后可协助选择目录，并尝试隐藏新标签页底栏。开发者模式和权限提示仍由你确认。 |
| macOS 27 独立屏保 | 用命令行 `scenepack apply 文件.scenepack --only lock` 安装。 在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」选择新屏保。装好后也可在景匣首页点「演示屏保」直接播放包内视频。 |
| macOS 15 航拍 | 仅适配已下载并联动的「红杉国家公园日出」。替换共享缓存会影响使用它的其他账户，写入和还原需要管理员授权。[查看限制](pack/README.md) |

**开机输入密码的画面仍由 macOS 管理。** 开启 [FileVault](https://support.apple.com/guide/security/volume-encryption-with-filevault-sec4c6dc1b6e/1/web/1) 的 Mac 在启动时先解锁磁盘。那时景匣还没运行。屏保在登录后的用户会话里播放，[屏保计时](https://support.apple.com/zh-cn/guide/mac-help/mchl4b68853d/27/mac/27)和密码验证保持原样。

## 撤销和卸载

只想停用就点「恢复原貌」。要撤回最后一批改动，点「撤销最近一次」。要逐批撤回并清理记录，选「更多 → 清理主题导入记录」。移除应用请选「更多 → 卸载景匣」，先看清单，再确认。

安装器登记过的应用、命令、可选 Skill 和已核验的备份会移到废纸篓。遇到后改的文件、未知内容或尚未恢复的 Dock，景匣会保留相关资料并说明情况。个人主题源文件和另装的屏保不在清理范围内。**请先在 Chrome 移除景匣扩展并恢复原主题**，用过景匣屏保的用户也请先在系统设置里另选一款。

命令行也能随时停用。以下命令按需单独执行，完整卸载前先退出景匣主窗口。

```sh
~/.local/bin/scenepack off --dry-run
~/.local/bin/scenepack off
~/.local/bin/scenepack uninstall --dry-run
~/.local/bin/scenepack uninstall --yes --themes-only
~/.local/bin/scenepack uninstall --yes
```

## 做自己的主题

装好 [scene-pack Skill](skills/scene-pack/SKILL.md) 后，在新的 Codex 会话里告诉它你想要什么。

> 用 $scene-pack 做一套海边夜市。白天访达用浅色遮阳棚，晚上用深蓝海面，把招牌留在窗口边角。先给我看日夜对照。给 VS Code 和 Codex 配好颜色，另存一份方便分享的小包，先不安装。

如果你没说常用软件，Skill 会先做通用版，按需问一次想重点做哪些应用。只要配色或已经选好软件时，就直接做。

也可以自己打包。下面的命令先用一个颜色做小包，再用仓库里的两张图做一份访达主题，最后一步只看导入计划。

```sh
~/.local/bin/scenepack design dusk.scenepack --id dusk --name 暮色 --accent '#318E9C'
~/.local/bin/scenepack create bay.scenepack --id bay --name 海湾 \
  --finder demo/art/finder-day.png --finder-dark demo/art/finder.png --apps demo/harbor/palette.json
~/.local/bin/scenepack plan bay.scenepack
```

[下载枫丹配色](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Fontaine-Colors.scenepack)可以直接试用湖水青和灯光金两套日夜配色。[枫丹示例](examples/fontaine/README.md)演示了如何用自己的素材制作带热点的桌面、分时屏保和离线自动导览。仓库提供配色、热点和构建工具。游戏画面和录屏请自备。

## 构建与检查

```sh
bash pack/build.sh .build/importer
python3 -B demo/build_preview.py .build/Tidal-Radio.html
bash demo/build.sh .build/tidal-radio
SCENEPACK_TEST_MOV="$PWD/demo/art/lock.mov" SCENEPACK_TEST_SKILL="$PWD/.build/importer/scene-pack" python3 -B -m unittest discover -s tests -p 'scene_*.py'
bash tests/app_studio.sh .build/importer/景匣.app
bash tests/motion.sh
bash tests/studio.sh
bash tests/gate_clip.sh
bash tests/gate_editor.sh
bash tests/movie_preview.sh .build/tidal-radio/aerial.mov
```

构建时请使用新的输出目录。内置示例含桌面、访达、终端、Chrome、应用配色和一段已转码的无声锁屏视频。第三行会从原片重新编码并生成六项主题包，需要硬件 HEVC 编码。只想展示网页时运行第二行即可。

主题包使用 ZIP 封装，包含素材、清单和文件摘要。景匣不会运行主题包里的命令。摘要能检测文件损坏，无法证明作者身份，请只导入可信来源的主题。

[设计参考与实测](docs/research.md) · [导入器说明](pack/README.md) · [主题格式](skills/scene-pack/references/format.md) · [JSON Schema](skills/scene-pack/references/manifest.schema.json) · [海岸绘制代码](demo/harbor/Harbor.swift) · [早期版本](docs/legacy-workshop.md)

[MIT 许可](LICENSE)适用于本项目可授权的代码、文档和原创潮汐电台素材。第三方角色、商标和应用图标归各自权利人所有。项目与相关游戏官方无关联。
