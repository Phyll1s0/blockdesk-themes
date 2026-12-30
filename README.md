# 景匣 ScenePack

[下载景匣 1.5.0 · Apple 芯片](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.5.0/ScenePack-Mac-arm64.zip) · [创作 Skill](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.5.0/scene-pack.zip) · [潮汐电台主题包](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.5.0/Tidal-Radio.scenepack) · [离线演示](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.5.0/Tidal-Radio.html)

在画面上把一个方框拖到灯塔，选「终端」，这座灯塔就能打开终端。换一套桌面，再切回来，灯塔还在原来的位置，海面上也还是你选的星光。

景匣是一个 Mac 应用。打开 `.scenepack`，就能预览桌面、Dock、访达、终端、Chrome 和锁屏动画。只喜欢访达的背景，就只勾访达。

![景匣首页，潮汐电台的海湾夜景和三张预览卡片](docs/home.png)

[安装景匣](#安装景匣) · [编辑桌面](#编辑桌面) · [自动化与锁屏](#自动化与锁屏) · [枫丹演示模板](examples/fontaine/README.md) · [撤销和卸载](#撤销和卸载) · [设计笔记](docs/research.md)

## 先试试潮汐电台

下载上面的离线演示，双击 `Tidal-Radio.html`。也可以[下载源码](https://github.com/Phyll1s0/blockdesk-themes/archive/refs/heads/main.zip)，解压后打开 `demo/index.html`。点海边小屋打开访达，点灯塔看终端，点天线看浏览器。按 **D** 切换白天和夜晚，按 **A** 对比纯色背景。网页里的窗口和文件都是示例，可以离线玩。

![潮汐电台，极光映在海面，灯塔的光束扫过海湾](docs/tidal-radio.gif)

## 安装景匣

需要 macOS 14 或更新版本、Xcode 命令行工具和 Python 3.9 以上版本。缺少命令行工具时先运行 `xcode-select --install`。项目在 Apple 芯片的 Mac 上测试，使用本地签名，尚未经过 Apple 公证。

**下载应用**　解压后把 `景匣.app` 放进「应用程序」。打开景匣即可预览内置主题，不用再装第二个桌面应用。如果 macOS 阻止打开，可以用下面的命令在本机编译。

**从源码安装**　下面的命令还会安装 `scenepack` 命令行工具，并登记卸载时需要检查的文件。升级时请继续使用原来的安装方式。

```sh
git clone --depth 1 https://github.com/Phyll1s0/blockdesk-themes.git
cd blockdesk-themes
bash install.sh
~/.local/bin/scenepack demo
```

最后一行打开潮汐电台的预览。右上角的日月按钮只切换预览。选好要改的项目，再点「导入所选」。景匣自带桌面和 Dock，平时打开「应用程序」里的「景匣」就行。

- 想让 Codex 帮你做主题，安装命令改用 `bash install.sh --with-skill`。
- 想先看安装位置，运行 `bash install.sh --dry-run`。请使用普通账户。
- 升级时在仓库目录执行 `git pull --ff-only`，再运行原安装命令。安装器会编译并核对文件。已登记且内容相同的组件留在原位。只更新 Skill 或命令行时，景匣和桌面可以继续运行。
- 如果应用本身有变化，请先退出景匣主窗口。安装器会把核验通过的旧版应用移至废纸篓。如果旧版湖畔工坊开启了登录启动，请先关掉该项。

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

关闭这个开关只影响以后的登录。想现在就恢复系统 Dock，点首页的「停止桌面」。这个开关和桌面菜单共用同一个登录项。换主题不会改变你的选择。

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

只想换回上一套，点首页的「撤销最近一次」。想从头开始，点「还原所有主题」。要连景匣一起移除，点「卸载景匣」，先看清单，再确认。

安装器登记过的应用、命令、可选 Skill 和已核验的备份会移到废纸篓。遇到后改的文件、未知内容或尚未恢复的 Dock，景匣会保留相关资料并说明情况。个人主题源文件和另装的屏保不在清理范围内。**请先在 Chrome 移除景匣扩展并恢复原主题**，用过景匣屏保的用户也请先在系统设置里另选一款。

命令行可先查看卸载范围。下面三行按需选一行。完整卸载前先退出景匣主窗口。

```sh
~/.local/bin/scenepack uninstall --dry-run
~/.local/bin/scenepack uninstall --yes --themes-only
~/.local/bin/scenepack uninstall --yes
```

## 做自己的主题

装好 [scene-pack Skill](skills/scene-pack/SKILL.md) 后，在新的 Codex 会话里告诉它你想要什么。

> 用 $scene-pack 做一套海边夜市。白天访达用浅色遮阳棚，晚上用深蓝海面，把招牌留在窗口边角。先给我看日夜对照，再打成一个包，先不安装。

也可以自己打包。下面的命令用仓库里的两张图做一份访达主题，最后一步只看导入计划。

```sh
~/.local/bin/scenepack create bay.scenepack --id bay --name 海湾 \
  --finder demo/art/finder-day.png --finder-dark demo/art/finder.png
~/.local/bin/scenepack plan bay.scenepack
```

[枫丹示例](examples/fontaine/README.md)演示了如何用自己的素材制作带热点的桌面、分时屏保和离线自动导览。仓库提供配色、热点和构建工具。游戏画面和录屏请自备。

## 构建与检查

```sh
bash pack/build.sh .build/importer
python3 -B demo/build_preview.py .build/Tidal-Radio.html
bash demo/build.sh .build/tidal-radio
python3 -I -B -m unittest discover -s tests -p 'scene_*.py'
bash tests/motion.sh
bash tests/studio.sh
bash tests/gate_clip.sh
bash tests/gate_editor.sh
bash tests/movie_preview.sh .build/tidal-radio/aerial.mov
```

构建时请使用新的输出目录。内置示例含桌面、访达、终端、Chrome 和一段已转码的无声锁屏视频。第三行会从原片重新编码并生成五项主题包，需要硬件 HEVC 编码。只想展示网页时运行第二行即可。

主题包使用 ZIP 封装，包含素材、清单和文件摘要。景匣不会运行主题包里的命令。摘要能检测文件损坏，无法证明作者身份，请只导入可信来源的主题。

[导入器说明](pack/README.md) · [主题格式](skills/scene-pack/references/format.md) · [JSON Schema](skills/scene-pack/references/manifest.schema.json) · [海岸绘制代码](demo/harbor/Harbor.swift) · [早期版本](docs/legacy-workshop.md)

[MIT 许可](LICENSE)适用于本项目可授权的代码、文档和原创潮汐电台素材。第三方角色、商标和应用图标归各自权利人所有。项目与相关游戏官方无关联。
