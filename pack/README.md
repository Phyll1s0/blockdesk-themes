# 景匣 ScenePack

景匣 1.10.3 可以打开 v1 到 v5 的 `.scenepack`。v5 的工具栏和窗口可在图鉴里试用。必需布局若未完整支持，只能预览和收藏。九个组件各自可选。只放一张图也能打包。制作时按[素材清单](../skills/scene-pack/references/guide.md)命名，导入时先预览，再选择实际要改的部分。

主菜单可由桌面热点 `menu` 打开。作者能为 `launcher` 提供头像和分时近景。[查看清单写法和快捷轮盘操作](../skills/scene-pack/references/worlds.md#给主菜单换一张近景)。查看 `world` 的输出时，`available` 是包内组件，`components` 是快速切换范围。按上次选择启用会额外检查本机保存的版本和组件。

同一个 `.scenepack` 也能换界面。以[车站主题模板](../examples/roscaelifer/)为例，Esc 打开频道菜单，B 进入应用仓库，Tab 打开分区轮盘，M 展开地图。作者可以单独指定其中一项。没有指定的界面沿用原来的样式。应用图标来自这台 Mac，快捷位置和常驻侧栏的选择保存在本机。

## 在 Mac 上试用

1. 用景匣打开本地 `.scenepack` 文件，点击左侧预览旁的组件名查看效果。双图桌面可预览白天和夜晚。Chrome 有多张图时，可用数字切换。
2. 新桌面包可在「随包启用」里核对后点「一键启用」。缺少的视频沿用现状。想逐项选择，点「自己选组件」再点「应用所选」。只存一份副本请点「只收藏」。已匹配的素材自动跳过。「需设置」或「不可用」的项目不影响选装其他部分。
3. 首页「恢复原貌」随时停用，保留个人主题和编辑。「撤销最近一次」只处理最后一批导入。自己又改过的设置会在结果中标明，请按提示检查冲突。

| 组件 | 当前能做什么 | 限制 |
|---|---|---|
| 桌面 | 景匣自带桌面和 Dock。每套桌面分别保存动效、热点、五种颜色和 Dock 样式 | 运行时默认隐藏系统 Dock，停止桌面后恢复 |
| 桌面上沿与 Dock | 导入横幅、图标、悬停和运行状态等[独立图案](../skills/scene-pack/references/artwork.md)。支持日夜图、应用底座和指定应用的图标 | 只影响景匣界面。单选时写入当前桌面，和桌面一起选时写入新桌面 |
| 应用配色 | 内置日夜色板和[应用适配](../skills/scene-pack/references/applications.md)。选择目标，查看写入位置 | Codex 可在「更多 → 应用连接」中开启跟随，Slack 手动导入。Google 首页和结果页搜索栏可与新标签页共用[本地扩展](../docs/chrome.md) |
| 文件外观 | 在「调整主题 → 文件图标与标签」修改 14 类图标和标签，可直接用 PNG | 先选文件夹并核对第一层。每批最多 100 项。切换主题不复用真实文件的操作范围。[范围与撤销](../skills/scene-pack/references/items.md) |
| 解锁动画 | 选一段无声 MOV 或 MP4，解锁后播放一次，也可在登录成功后复用 | 需要运行景匣桌面。开机密码验证仍由 macOS 显示。不会修改登录项 |
| 访达 | 随系统外观切换两张背景，单图自动调整 | 切换仅在当前登录期间生效，不注入 Finder 或加入开机启动 |
| 终端 | 为默认和启动配置派生新样式，保留字体和 shell | 在新窗口查看，必要时正常重开终端，已有会话保持原样 |
| Chrome | 生成标签栏主题、新标签页、Google 样式三个本地目录 | 点击[「安装到 Chrome」](../docs/chrome.md)拖入文件夹，或授权后让助手在扩展页代填目录。安装后默认自动隐藏已确认的同款新标签页底栏，可取消勾选。开发者模式、最终选择、网站权限和移除操作由用户决定 |
| 锁屏动画 | macOS 27 在当前账户的系统航拍里添加并选中视频。导入页默认不勾选 | 会更换系统墙纸。保留独立的空闲屏保和计时。已在 macOS 27.3 验证，目录格式没有公开保证 |
| 动态屏保 | macOS 27 的命令行 `--only lock` 可将带时间层的 10 位 HEVC MOV 编译为当前用户的独立 .saver，安装在 ~/Library/Screen Savers | 在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」选择。保留现有屏保选择与计时，无法替换开机登录 |
| macOS 15 锁屏 | 可选的共享航拍缓存适配 | 仅适配 macOS 15 已下载和联动的「红杉国家公园日出」。会影响使用同一缓存的其他账户，系统更新可能还原。保持密码验证、FileVault、自动休眠与锁屏计时不变 |

无需管理员权限即可用普通组件。只有真正写入共享航拍缓存时，终端会通过系统 sudo 请求一次授权。景匣不接收或保存密码。以后恢复航拍是另一次独立操作。系统隐私权限或 Chrome 许可可能另有提示。

## 暂停、还原和卸载

首页右上角有三个入口。**暂停外观** 会收起工作区外观，保留锁屏和登录选项。**恢复原貌** 还会关闭景匣登录项和解锁效果，应用和主题都留着。要移除软件，点 **卸载景匣**，核对范围后确认一次。也可以在景匣桌面上右键，从菜单底部打开同一张确认单。

卸载会把已登记的应用、命令行、Skill 和已核验的本机设置移到废纸篓。原始文件、录屏和「我的主题」里的包会保留。以后如果要恢复个人的解锁片段，先确认它在包里或另存了原片。若检测到手动编辑，景匣会保留冲突项目和恢复记录。Chrome 里的扩展仍由浏览器管理。

## 首次连接和换装结果

在「更多 → 应用连接」开启 Codex 跟随。景匣通过桌面端「外观」核对浅色和深色，保存原配色，保留字体与当前明暗模式。安装版应用、主题库、桌面切换和 `scenepack` 命令使用同一选择。未连接时只导出配色文本。若系统要求验证，请在系统窗口完成，主题包不能授予权限。

命令行结果中，`codexStatus` 为 `verified` 表示实际读回了两套配色。重复选择未发生改动的主题时，`unchanged` 沿用上次成功核对记录，不会再次打开设置。`restored` 表示已还原。遇到 `attention` 看 `codexWarning`，保留当前手动改动和原备份。在应用内点「重新核对并同步」可强制重查。若出现 `googleWarning`，请检查本地扩展和保留的用户改动。

## 收藏、使用和停用

打开预览只做检查。收藏后，景匣会在当前账户保存一份经过核验的副本。即使原文件移动，主题库仍可用。相同内容只存一份，名称相同的不同版本也可以同时收藏。「从主题库移除」只回收该副本，已安装的效果可以单独停用。

- `wear 文件.scenepack --dry-run` 列出可联动的桌面、上下栏、访达背景、终端和本机已接入的应用配色。检查 `rows` 和 `restore`，用 `wear 文件.scenepack --expect DIGEST` 应用并收藏。等价的自选入口为 `apply --workspace --remember`，需要同时指定桌面和目标。不会改普通文件、安装新的 Chrome 组件、更换系统锁屏或改登录项。已连接的 Google 可以跟随。个人解锁视频保持原样，主题可通过 `interface.entry` 单独指定换入和解锁后的内置效果。换回未指定的主题时恢复个人效果。
- `off --workspace` 暂停上述外观。之后用 `switch THEME_KEY` 恢复已确认的选择。两条命令都可加 `--dry-run` 预览。
- `apply --remember` 成功后记录本次所选组件、应用和明暗模式。`switch` 使用该记录，切换前重新读包核验。
- `--replace` 需要同时勾选桌面。等待这批组件应用成功，再恢复本次省略的景匣访达背景、终端、应用配色、解锁片段与系统墙纸。收尾遇到手动修改会报告保留项。
- `off` 逐项核对并停用，包含登录项和解锁动画。不会动锁屏姓名、密码和计时。已授权跟随且仍匹配的 Codex 配色从备份恢复。手动导入的颜色和 Chrome 自己的开关由原应用管理。卸载会另行核验导入记录与安装文件。

```sh
scenepack library add evening.scenepack
scenepack library list
scenepack apps
scenepack plan evening.scenepack --only apps --targets common
scenepack apply evening.scenepack --remember --only apps --targets common
scenepack switch THEME_KEY --dry-run
scenepack off --dry-run
```

### 单独改上下栏

打开预览，选择「调整主题 → 上下栏图案」。替换一个或多个位置，可分别用白天和夜晚的 PNG。选「精简、常用、放满」查看横幅两端。在桌面编辑器里也可以直接打开这组图案。

命令行先用 `plan`。将下面的 `DIGEST` 和 `TARGET` 换成同一次计划的 `digest` 与 `barTarget`。如果还要换桌面，两条命令的 `--only` 都用 `desktop bars`。每个主题有自己的应用图标列表。预览后若目标桌面变了，景匣会要求重新选择。

```sh
scenepack plan theme.scenepack --only bars
scenepack apply theme.scenepack --only bars --expect DIGEST --bar-target TARGET --remember
scenepack status
```

景匣桌面运行时，`barLayers` 是实际读出的图案数，`expectedBarLayers` 是本机保存的图案数。`barNight` 表示采用夜图。`topArtwork` 和 `dockArtwork` 表示当前时段是否读出对应的横幅。`headerMode` 固定为 `system`。桌面上沿的图案会在 `menuInset` 以下淡入壁纸，`menuBadge` 用来检查是否启用了原生菜单栏里的主题徽记。

### 主题包的体积

v3 支持独立图案、文件规则、锁屏与解锁两段视频。色板、图片和视频都可以省略。重复的 PNG 只保存一份，接收者自己的软件清单、文件路径、授权和安装记录保留在本机。

```sh
scenepack upgrade old.scenepack with-colors.scenepack
scenepack share theme.scenepack short.scenepack --mode clip --seconds 15
scenepack share theme.scenepack complete.scenepack --mode full
scenepack share theme.scenepack lite.scenepack --mode lite
scenepack share theme.scenepack colors.scenepack --mode colors
scenepack colors theme.scenepack
```

`upgrade` 给旧包加日夜色板。默认另存选 `clip`，截取约 15 秒锁屏的原始压缩帧，比较样本和时间，保留图片与整段解锁片。`full` 带完整原片，`lite` 去掉两段视频，`colors` 只留配色。每次选新的输出文件名，沿用原署名和使用范围。

## 按锁屏键就播放

在「自动化与锁屏」点「选择」或「更换」。点缩略图左上角的播放键，只看视频，不切换墙纸。可从已安装的主题屏保取视频，也可选 1 至 3 段本地 MOV 或 MP4。素材需要无声、横向、SDR、单轨、时长 1 到 600 秒。景匣会在本机准备带有时间层的 HEVC，再核对播放器实际打开的视频。直接添加不要求手动运行转码脚本。

```sh
scenepack wallpaper add --clip 白天 day.mp4 --clip 黄昏 dusk.mp4 --clip 夜晚 night.mp4 --pick 3
scenepack wallpaper status
scenepack wallpaper select 视频编号
scenepack wallpaper restore
```

`--pick` 从 1 开始，默认用第一段。`status` 会列出视频编号。`restore` 保留视频，恢复使用景匣之前的墙纸。撤销导入会收回这一批添加的文件。系统更新改动了目录或用户改过素材时，景匣会保留有冲突的文件。按显示器或空间使用不同墙纸的配置目前不支持自动切换。

从主题包导入时，图形界面的「锁屏动画」等同于 `scenepack apply 文件.scenepack --native-lock --only lock`。在 `plan` 中也加上 `--native-lock` 可先读计划。旧命令的含义保持不变，省略该标志会安装独立屏保。

### 给每张锁屏配一段解锁视频

在主题预览里可以直接勾选「解锁动画」，也可在「另存主题」替换片段。未启用包内片段时，以下步骤为本机图库的某张锁屏单独设置效果。「解锁开门」默认关闭。先在「自动化与锁屏」里选好锁屏动画，点「解锁开门」旁的「选视频」。用自己的横向 MOV、MP4 或 M4V 录屏。最长一小时，最大 2 GB，要求单个可编辑视频轨，无旋转标记。请先确认画面里没有账号、消息或密码。

1. 拖动起点和时长，或用旁边的箭头每次微调 0.05 秒。选取 0.5 到 6 秒。点「播放片段」试看，点「取消」放弃本次修改。
2. 点「保存片段」。景匣在本机生成无声副本，最高 1920 × 1080、60 帧每秒。录屏里的声音不会写进副本。原片可以移走。正在使用的锁屏如果已切换，本次保存会停止。
3. 回到「自动化与锁屏」，点「预览」看全屏效果。喜欢再打开开关。切换锁屏会同时换用配好的片段。没有配过视频时，景匣会显示约 1.5 秒的内置开门动画。
4. 选「编辑视频 → 恢复内置开门」可将当前副本移至废纸篓。替换时也会回收旧副本。仅还原主题会保留副本，完整卸载会移走核验通过的副本。原录屏、其他文件和有冲突的目录都会保留。

内置动画使用当前景匣墙纸的缩略图，读不到时只绘制门。自选视频居中铺满屏幕，结束前淡出，下面是原来的窗口。景匣只在系统完成解锁并返回当前用户的桌面后播放，面板不接收鼠标或键盘。启用减弱动态效果、低电量模式、过热、暂停桌面或关闭桌面动效时跳过自动播放。

运行 `scenepack status` 可以查看 `unlockGate`。打开开关后，`gateFrames` 和 `gateVideo` 分别表示最近一次自动播放在主屏实际呈现的帧数，以及是否用了自选片段。首次自动播放前没有这两项。手动预览不改变它们，重启桌面即清空。使用自带素材生成内置开门的无声示意片，可运行 `bash demo/render_gate.sh /tmp/door.mp4`，需要 FFmpeg。

## 先编辑，再导入

打开含桌面的包，选「桌面 → 编辑这套桌面」。编辑器使用已校验的桌面副本。保存只写本机偏好，导入时按原桌面内容的 SHA-256 取回。仅切换主题不会丢失编辑记录。两处同时修改时，较早打开的窗口会提示重新打开。已安装的主题也可以从首页「编辑桌面」进入。

点「导出桌面包」生成一个保留日夜图、热点、五色、动效和 Dock 大小的本地副本。有独立图案时也会打包原始 PNG。要连同其他组件一起分享，请回到原包，点「另存主题」，勾选「带上本机的热点、动效和上下栏图案」。完整步骤见[主题格式](../skills/scene-pack/references/format.md)。

「自动化与锁屏」里的「登录后自动启动」与桌面菜单共用景匣桌面的 macOS 登录项。只在当前用户登录后启动桌面和 Dock。返回应用时会重新读取系统状态。首页「恢复原貌」和完整卸载都会关闭景匣登录项。单独撤销一次导入不会修改登录项。

macOS 27 支持核对「显示用户名和照片」。点隐藏或恢复后需确认，获得系统设置控制权限后才尝试点击这个开关。遇到系统验证、找不到开关或名称不明确时停下。景匣不处理验证窗口，不改登录方式。登录项和锁屏选项都不会写入主题包。

## 创作与开发

从源码根目录执行下列命令。需要 macOS 14 或更新版本、Xcode 命令行工具及 Python 3.9+。本机版是 Apple Silicon 本地签名构建，未做 Apple 公证。其他机器建议从源码编译。在仓库根目录执行 `bash install.sh --with-skill` 安装景匣、命令和创作 Skill。桌面组件随应用构建。

```sh
bash pack/build.sh /tmp/scene-release
python3 -B -m unittest discover -s tests -p 'scene_*.py'
BLOCKDESK_ENGINE="/tmp/scene-release/景匣.app/Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop" bash tests/studio.sh
python3 -B tests/chrome_export.py
swiftc pack/ChromeState.swift tests/chrome_status.swift -o /tmp/scene-release/chrome-status
/tmp/scene-release/chrome-status
python3 pack/pack.py create evening.scenepack --name 暮色 --id evening --terminal night.png
python3 pack/pack.py check evening.scenepack
python3 pack/pack.py plan evening.scenepack
```

构建产物包括景匣应用与可独立安装的 scene-pack 创作 Skill。给 Skill 一句描述即可指定所需组件，例如「用我给的海边照片设计黄昏主题，只做终端和访达，文字偏暖，桌面和锁屏保持不变，先打包预览」。创作流程见 [Skill](../skills/scene-pack/SKILL.md)，数据布局见 [格式说明](../skills/scene-pack/references/format.md) 和 [JSON Schema](../skills/scene-pack/references/manifest.schema.json)。

无声素材可在支持硬件编码的 Mac 上用 `swift pack/encode.swift input.mov output.mov 1` 生成 10 位 HEVC 分层 MOV，再作为 `--lock` 输入。分层逻辑采用 [Apple VideoToolbox 的 BaseLayerFrameRate](https://developer.apple.com/documentation/videotoolbox/kvtcompressionpropertykey_baselayerframerate)，参考[解锁黑屏的原因分析](https://github.com/AlexisBCD/macos-custom-video-wallpaper-fix)。仅在使用 macOS 15 航拍适配时，连续进行两次手动锁屏与解锁，核实每次都能播放。

包内摘要检测内容损坏，不能证明作者身份。只使用可信来源的包。私有导入记录在 `~/Library/Application Support/Blockdesk Workshop/Packs/transactions`。请保留记录及原片备份，勿将该目录上传或打包。
