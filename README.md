# 景匣 ScenePack

景匣把 Mac 桌面、Dock、访达、终端、Chrome 和屏保放进一份 `.scenepack` 主题包。打开包，先看每一项会变成什么样。只喜欢访达的背景，就只勾访达。

![景匣首页，潮汐电台的海湾夜景和三张预览卡片](docs/home.png)

[安装景匣](#安装景匣) · [做自己的主题](#做自己的主题) · [枫丹演示模板](examples/fontaine/README.md) · [撤销和卸载](#撤销和卸载) · [设计笔记](docs/research.md)

## 先试试潮汐电台

[下载源码](https://github.com/Phyll1s0/blockdesk-themes/archive/refs/heads/main.zip)，解压后双击 `demo/index.html`。点海边小屋打开访达，点灯塔看终端，点天线看浏览器。按 **D** 切换白天和夜晚，按 **A** 对比纯色背景。网页里的窗口和文件都是示例，可以离线玩。

![潮汐电台，极光映在海面，灯塔的光束扫过海湾](docs/tidal-radio.gif)

## 安装景匣

需要 macOS 14 或更新版本、Xcode 命令行工具和 Python 3.9 以上版本。缺少命令行工具时先运行 `xcode-select --install`。项目在 Apple 芯片的 Mac 上测试，使用本地签名，尚未经过 Apple 公证。

```sh
git clone --depth 1 https://github.com/Phyll1s0/blockdesk-themes.git
cd blockdesk-themes
bash install.sh
~/.local/bin/scenepack demo
```

最后一行只打开预览。选好要改的项目，再点「导入所选」。景匣 1.2 自带桌面和 Dock，只需打开「应用程序」里的「景匣」。潮汐电台是内置主题。

- 想让 Codex 帮你做主题，安装命令改用 `bash install.sh --with-skill`。
- 想先看安装位置，运行 `bash install.sh --dry-run`。请使用普通账户。
- 升级时先退出景匣主窗口，在仓库目录执行 `git pull --ff-only`，再运行原安装命令。安装器会把核验通过的旧版应用移至废纸篓。如果旧版湖畔工坊开启了登录启动，请先关掉该项。

## 让桌面动起来

导入桌面后，在首页点「启动桌面」。运行期间景匣默认隐藏系统 Dock，点「停止桌面」就能恢复。右上角的日月按钮只切换首页预览。

点 **调节桌面**，试试「水光」和「星夜」。可以让场景跟随系统，也可以单独固定在白天或夜晚。选好气泡、星光或混合效果，再拖动密度和速度，点一下画面看涟漪。带灯光热点的场景还能调节呼吸光。点「应用」保存，点「取消」放弃。设置会沿用到下一套主题。

![景匣调节桌面，左边是夜晚海湾的预览，右边是星光、速度、密度和点击反馈](docs/tuning.png)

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

### 其他组件

| 项目 | 导入后在哪里看 |
| --- | --- |
| 终端 | 打开新窗口查看背景和文字配色。已有会话保持原样。 |
| Chrome | 在首页点「Chrome 外观」。[安装助手](docs/chrome.md)分开处理标签栏、新标签页和 Google 外观。授权后可协助选择目录，并尝试隐藏新标签页底栏。开发者模式和权限提示仍由你确认。 |
| macOS 27 屏保 | 在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」选择新屏保。装好后也可在景匣首页点「演示屏保」直接播放包内视频。 |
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
bash tests/movie_preview.sh .build/tidal-radio/aerial.mov
```

构建时请使用新的输出目录。内置示例有桌面、访达、终端和 Chrome 四项。第三行需要硬件 HEVC 编码，会再加入一段无声视频，生成完整的五项主题包。只想展示网页时运行第二行即可。

主题包使用 ZIP 封装，包含素材、清单和文件摘要。景匣不会运行主题包里的命令。摘要能检测文件损坏，无法证明作者身份，请只导入可信来源的主题。

[导入器说明](pack/README.md) · [主题格式](skills/scene-pack/references/format.md) · [JSON Schema](skills/scene-pack/references/manifest.schema.json) · [海岸绘制代码](demo/harbor/Harbor.swift) · [早期版本](docs/legacy-workshop.md)

[MIT 许可](LICENSE)适用于本项目可授权的代码、文档和原创潮汐电台素材。第三方角色、商标和应用图标归各自权利人所有。项目与相关游戏官方无关联。
