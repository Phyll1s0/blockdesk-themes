# 从一套桌面到常用软件

如果想知道这次 Mac 试用分支怎样改进创作流程，先看[两轮独立试做、实现参考和复测方法](skill-trial.md)。

## 先把同一个主题用在两台 Mac 上

设想一位作者用 VS Code 和 Slack，收到主题的朋友用 Cursor 和微信。两人想保留海湾夜景、湖水的青色和灯塔的橙色，各自安装的软件却不同。把每款软件的完整配置装进主题包，文件会越做越大，还容易带出作者自己的偏好。

景匣 1.7 把两件事分开。作者在包里决定画面、日夜配色和少数用途的例外。使用者预览后在自己的 Mac 上选要改的软件。下面四个项目分别解决了这个过程中的一个问题。

| 参考 | 在景匣里怎么用 | 实现和验证 |
| --- | --- | --- |
| [Scene](https://github.com/InsaneArts/Scene) 的跨应用配色、按应用检查和还原 | 一套编辑器配色供 VS Code 及同类软件共用。先看目标文件再决定，撤回时只处理景匣写的片段。手动改过的地方保留。 | [生成目标](../pack/adapters/appfiles.py) · [设置改写](../pack/adapters/editor_colors.py) · [写入、切换与冲突测试](../tests/scene_styles.py) |
| [Deskworlds](https://github.com/chaseleantj/deskworlds) 的桌面交互和节能 | 将交互范围从桌面延伸到正在用的窗口。可选描边只跟随普通前台窗口，避开贴边、全屏和弹窗。休眠、锁屏、过热和低电量时停下。 | [窗口定位](../macos/Desktop/FocusTrim.swift) · [渲染和多屏测试](../tests/motion.swift) |
| [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin) 的本地主题库、检查与恢复 | 每张卡片有本地副本、封面和上次选择。切换前再验内容，完成后才记住这次选择。首页可以一键停用。Codex 通过外观设置导入颜色。 | [主题库](../pack/library.py) · [恢复](../pack/lifecycle.py) · [切换回归](../tests/scene_library.py) |
| [Aether](https://github.com/omacom/aether) 的取色、实时预览和局部调色 | 从画面提取颜色，切换聊天、代码、终端和阅读示意。调暗代码底色，其他用途继续继承通用值。检查两种模式的正文对比度。 | [取色](../pack/extract.swift) · [配色编辑](../pack/AppStudio.swift) · [格式](../skills/scene-pack/references/format.md) |

这些交互和数据结构在景匣中实现。安装时无需下载上述项目，也无需改动其他应用的程序包。此版本没有加入在线商店、第三方脚本或 3D 引擎。

## 同一种功能，两种画法

把海湾和水城的壁纸遮住。只看按钮，海湾的波形、灯塔和调谐盘应该能和水城的拱桥、提灯、金线区分开。为此，作者交付 [PNG 图案和布局数据](../skills/scene-pack/references/artwork.md)，景匣负责命中区域、应用识别、文字、横幅伸缩和日夜切换。功能相同，作者可以从轮廓开始重画。小软件保留可辨认的应用原图，用一个通用底座融入场景。常用软件可以在主题里单独指定。

[编辑器](../pack/StudioArtwork.swift)和[运行中的 Dock](../macos/Scene/DockDrawing.swift)使用同一套图案绘制逻辑。打开「上下栏图案」，切日夜，试精简和放满，再把一个图标换成自有原图。导出后重新解包，比对原始 PNG。只发一张图时，核对其余位置没有被重置。最后用 [A、B 两次切换与撤销测试](../tests/scene_v3.py)验证独立的主题记录。

## 试一遍配色与分享

用潮汐电台打开「应用配色」。把「代码 → 深色」的底色改深一点，再切回通用预览，确认聊天背景未变。把正文色调到和面板接近，检查可读性提示。撤销后另存「只分享配色」，重新打开。包中应只有清单、两套颜色和用途差异。再选「不含视频」，检查桌面和访达仍在，视频已去掉。

[VS Code 颜色表](https://code.visualstudio.com/api/references/theme-color)用于映射工作区、标签和编辑区。其他文件目标各用其支持的入口，见 [iTerm2](https://iterm2.com/documentation-dynamic-profiles.html)、[Typora](https://support.typora.io/About-Themes/)、[Obsidian](https://help.obsidian.md/snippets)、[Ghostty](https://ghostty.org/docs/features/theme) 和 [Zed](https://zed.dev/docs/themes)。应用内导入请参考 [Codex 外观设置](https://learn.chatgpt.com/docs/reference/settings#appearance) 和 [Slack 自定义主题](https://slack.com/help/articles/205166337-Change-your-Slack-theme)。[Codex 社区格式](https://codextheme.org/guide/how-to-create-a-codex-theme)与 [Slack 四色顺序](https://slack.green/en/blog/slack-themes)可能随版本变化。遇到不接受的版本可以逐项复制色值。

## 一张枫丹桌面，还能调什么

在枫丹演示里，访达的文件名需要在日夜两张图上都看得清。换回枫丹时，景匣还得记得气泡的速度、提灯的位置和 Dock 的配色。[AuraFlow](https://github.com/mkanami/AuraFlow) 启发了独立的密度和速度控制。演示步骤如下。

## 一分钟验收

1. 打开一套带日夜图和灯光热点的主题。选「水光」，再选「星夜」，点击预览检查涟漪。点「取消」后重新打开，检查设置是否保留原值。
2. 选择「跟随系统」和气泡，将密度调到 135%，速度调到 85%，点「保存并应用」。连续两次执行 `~/.local/bin/scenepack status`。播放时应看到 `sample` 的位置或透明度变化。若状态已暂停，先看原因。
3. 访达分别看浅色和深色。把桌面固定在夜晚，不应连带改变系统外观或访达配色。
4. 用「演示屏保」查看包内视频，确认计时前进。关闭后再打开一次。验证系统屏保要另去系统设置预览。开机第一次输密码是独立环节。
5. 查看卸载预览，检查是否列出要撤销的批次、需要手动移除的浏览器项目和保留的内容。演示时点取消即可。

## 换回枫丹时检查什么

1. 在热点页拖动钟楼，再拉动一角。连续撤销两次，钟楼应该回到原位。拖到提灯上时两个框会标红，保存和导出会暂停。
2. 打开「测试点击」。点提灯，只切换预览。点相机，检查动作名称。打开「本机裁切」，确认常用物件仍然露在屏幕里。
3. 切到外观页，用「暮紫」试试不同的面板色，看文字对比度和两种 Dock。取消后重开，应恢复上次保存的颜色。
4. 枫丹选择气泡，潮汐电台选择星光。反复切换，两套各自保留设置。同名但底图不同也要分开。
5. 另存桌面包并检查，包里只应有清单和桌面配置。系统设置、账户信息、安装记录和本机路径不能随包导出。

这些检查里的坐标、存档、导出和跨进程切换见 [studio.sh](../tests/studio.sh)。锁屏姓名和头像独立核对，切换桌面时无需再次授权。

## 按锁屏键和等屏保，走的是两条路

在 macOS 27.3 上，空闲屏保能按时播放，直接锁屏看到的却仍是系统默认图。锁定后再启动屏保也很快就停止。改用当前账户的航拍墙纸后，按原来的锁屏键就能看到石桥向前移动。独立的分时屏保仍然保留，20 分钟的计时也没动。

[AerialSwap 的技术记录](https://github.com/mxpalm/AerialSwap/blob/main/docs/TECHNICAL.md#the-aerialswap-group-findings-from-macos-272)解释了 macOS 27 如何在系统和用户目录间选择航拍清单。景匣在[独立适配器](../pack/adapters/aerial.py)里核对生效的版本，备份当前账户的目录和选项，添加专用分组。播放器载入所选文件后才显示「已加载」。目录没有公开兼容性保证，遇到未知结构就停止。

锁屏与解锁各有一个验收点。先按惯用锁屏键，确认看到移动的物体。解锁时看第一眼有没有闪出桌面，片尾检查原来的窗口能否立即接收输入。单纯唤醒或手动启动应用不应触发解锁动画。景匣不读取屏幕内容，系统接管验证期间不创建动画窗口。

### 解锁时先看到什么

一次实机测试中，主屏显示了近 200 帧视频，用户仍然看见解锁时先闪了一下桌面。原来的着色器在视频开头用 3.5% 的时长从透明淡入。对 3.35 秒的短片来说，最初约 117 毫秒会透出底下的窗口。

现在锁屏时先在内存里准备片头画面，超过 15 秒就释放解码器，保留最长边不超过 1920 像素的首帧。确认已回到当前账户的桌面后，景匣用首帧垫住视频，等每块屏幕各自显示第一帧后再撤下。视频从完全不透明开始，最后八分之一淡回桌面。用同一段录屏再试，解锁后直接看到了门。

可运行 `bash tests/gate_clip.sh` 检查画面的透明度。实机用 `scenepack status` 读最近一次的结果。`gateOpeningReady` 说明开始时已备好首帧。`gateFirstFrameMS` 是景匣请求播放到主屏显示第一帧视频的时间，包含显示静帧的时间。`gateVideo` 和 `gateFrames` 分别表示用了视频和主屏显示的帧数。只靠这些数值无法判断人眼是否看到了闪屏。

[一个 SDDM 主题的播放逻辑](https://github.com/rockosdev/genshin-fedora/blob/main/Main.qml#L49-L98)把循环背景和进门动画分成两段。在景匣中，循环画面仍由 macOS 自己播放。用户可以为每张锁屏单独选一段本地录屏，景匣只保存用户截取的无声片段。播放时共用一条解码队列，所有显示器按同一时钟取帧。原片未加入仓库，也不需要为播放申请录屏权限。
