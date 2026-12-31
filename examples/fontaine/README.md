# 原神 · 枫丹幕间

[到主题馆试用枫丹](https://phyll1s0.github.io/scene-pack-themes/fontaine/) · [下载含石桥和开门的主题](https://github.com/Phyll1s0/scene-pack-themes/releases/download/collection-01/Fontaine.scenepack) · [素材说明](https://github.com/Phyll1s0/scene-pack-themes/blob/main/NOTICE.md)

这是一个本地创作示例。主题从用户自己的素材目录构建。仓库提供原创的拱桥、提灯、文件图标、热点、配色、构建脚本、离线预览模板和独立屏保源码。游戏画面与人物相关插画不随代码发布。

## 先试拱桥和提灯

[下载「枫丹 · 蓝金拱桥与提灯」](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Fontaine-Bars.scenepack)。在景匣 1.7 打开，选择「只改所选」，勾选「桌面上沿与 Dock」。确认当前桌面的名字，再点「应用所选」。只想预览也可以在日夜图之间切换。

桥拱在 Mac 菜单栏下方淡入桌面。菜单栏里的景匣徽记是一盏提灯，点开可以单独关闭淡纹或恢复普通图标。Dock 的金色底座、应用图标和运行状态各用一张图。要画自己的版本，参照[图案说明](../../skills/scene-pack/references/artwork.md)和[这组透明 PNG](bars/)。

## 只试配色

[下载「枫丹 · 湖光」配色包](https://github.com/Phyll1s0/scene-pack/releases/download/v1.7.0/Fontaine-Colors.scenepack)，用景匣 1.7 打开。通用配色取湖水的青蓝和路灯的金色，终端背景更深，阅读模式偏暖。可以直接点「配色与应用」预览，选择想适配的软件。

这份示例只用了[颜色数值](palette.json)。没有图片、视频或安装指令，也可以从仓库根目录自行生成。

```sh
python3 -B skills/scene-pack/scripts/scene.py design Fontaine-Colors.scenepack \
  --id fontaine-colors --name '枫丹 · 湖光' --palette examples/fontaine/palette.json \
  --version 1.7.0 --license MIT
```

## 从图片打包

将五张 PNG 放到 `Local/Fontaine/art/`，命名为 `day.png`、`night.png`、`finder.png`、`terminal.png` 和 `chrome.png`。还可以加一张 `finder-dark.png`，让访达在深色模式切到独立的夜景。没有这张图时会复用深色终端背景，主题包只保存一份相同的 PNG。桌面日夜两图要同尺寸，机位相同。更换构图后在 [zones.json](zones.json) 更新物件范围。每个矩形按左上角横坐标、纵坐标、宽、高填写相对于画布的比例。

| 桌面物件 | 桌面动作 |
| --- | --- |
| 提灯 | 新主题默认只切换景匣桌面。可在编辑器中调整 |
| 蓝色封面书 | 访达 |
| 巡轨船 | 默认浏览器 |
| 蓝色穹顶 | 终端 |
| 相机 | 照片 |
| 钟楼 | 时钟 |

上面的图片会生成桌面、桌面上沿与 Dock、访达背景、文件外观、终端、Chrome 和应用配色七项。文件外观使用[规则和文件夹图标](items/)，实际应用前在本机选文件夹、查看明细。主题包不记录这个文件夹的路径。访达背景会随系统切换日夜，文件图标用同一张图，建议在深浅底上都看一遍。

锁屏和解锁可以独立加入，缺哪一项就跳过哪一项。

- **按下锁屏键**　把一段无声的石桥循环放在 `login/sky.mov`。也可以用 `swift pack/encode.swift Local/Fontaine/login/day.mp4 Local/Fontaine/login/sky.mov 1` 生成。
- **验证通过后**　把自己的开门录屏剪成 0.5 至 6 秒，保留门出现、推开和白光过渡，去掉片尾等待。放在素材目录的 `entry.mp4` 或 `entry.mov`，只放一个。也可以在构建命令末尾加 `--entry 路径` 指定文件。两者都没有时，脚本还会找旧名 `解锁开门预览.mp4`。横向、无音轨、最高每秒 60 帧，详见[视频规格](../../skills/scene-pack/references/guide.md)。
- **需要重启登录后也播放**　打开生成的包，在「另存主题」勾选「登录后也播放」，并在本机开启「登录后自动启动」。登录密码和系统验证由 macOS 处理。

脚本还会生成仅配色的副本。有视频时另存无视频版，有锁屏视频时再另存默认约 15 秒的原画短片版。解锁动画在原画短片版里完整保留。

在仓库根目录执行以下命令。请用新的输出目录。脚本默认用仓库中的打包工具。若要测试与景匣 1.7 配套的 Skill，可先设置 `SCENE_PACK_SKILL="$HOME/.codex/skills/scene-pack"`。构建、检查和预览均不会导入。

```sh
mkdir -p .build
bash examples/fontaine/build.sh Local/Fontaine .build/fontaine
```

需要安装时，在景匣中打开生成的 `Fontaine.scenepack`，勾选所需组件。景匣自带桌面和 Dock。Chrome 导出后按[浏览器步骤](../../docs/chrome.md)启用。在 macOS 27 上，用景匣 1.7 或更新版本勾选「锁屏动画」，按锁屏键就能看到包里的视频。此项会同时更换当前账户的系统墙纸。

白昼、黄昏、夜晚三段都有时，从「自动化与锁屏 → 更换 → 选择视频」一次加入三段，点缩略图选定按锁屏键时看的那一段。也可以用下面的命令把三段加入图库，先用夜晚。

```sh
scenepack wallpaper add --clip 白昼 login/day.mp4 --clip 黄昏 login/dusk.mp4 --clip 夜晚 login/night.mp4 --pick 3
```

只想换一段开门录屏时，把 `entry.mp4` 单独放到空文件夹，点「做主题」，打开新包，只勾「解锁动画」。应用后可在「自动化与锁屏」里预览。若偏好不同锁屏各用一段本机视频，先撤销包内解锁片段，再去「解锁开门」为选中的锁屏视频设置。想让空闲屏保随时间变化，可选用[独立屏幕保护程序](screensaver/README.md)。这些设置都保留系统验证。

## 在景匣里调枫丹

打开生成的包，在「桌面」下点「编辑这套桌面」。如果已经在用枫丹，在首页点「编辑桌面」即可。

- **动效** 从[枫丹的气泡参数](appearance.json)开始。密度 135%，速度 85%，跟随系统日夜。可和[海湾的星光](../../demo/harbor/appearance.json)对比。
- **热点** 拖动钟楼、提灯或桌上的书，拉动四角调范围。切到「本机裁切」，再点「测试点击」。点提灯只预览日夜，点书本只显示访达动作。原始坐标在 [zones.json](zones.json)。
- **外观** 拿蓝色面板和金色灯光作对照，检查 Dock 图标和底座的对比度。菜单栏只留一盏提灯，拱桥不遮挡系统菜单。

点「保存到此主题」，导入时就会用你设的这套参数。如果正在使用这套桌面，点「保存并应用」。导出只打包桌面，记得为新文件另取名字。

## 本地演示

在本机打开 `Preview.html`，点「自动导览」即可演示。约 38 秒内依次展示分时天空、桌面热点、昼夜访达、终端、Chrome、相册和两张桌面实景。加上三张编辑器截图后约 47 秒。导览后停留在可交互的桌面。随时点「退出导览」或按 Esc 即可接手当前画面。

演示页始终标注「景匣 · 本地演示」。窗口和文件列表都是示例，页面没有密码框，不收集输入，不读取用户文稿，不执行终端命令，也不会应用主题。向他人展示前，请检查本地截图中是否有账号、通知或其他个人信息。只展示有权使用的素材，不要把本地演示目录提交到公开仓库。

### 生成预览页

先用上面的构建命令生成两张桌面实景，生成实景时需要安装景匣。将有权使用的标题页静图保存为 `login/sky.jpg`，三段无音轨屏保素材分别保存为 `login/day.mp4`、`login/dusk.mp4`、`login/night.mp4`。可选的 `art/newtab.png` 用于展示 Chrome 新标签页效果，缺少时展示 Chrome 背景。深色访达优先使用 `art/finder-dark.png`，缺少时调暗原图。

```sh
mkdir -p Local/Fontaine/preview
cp .build/fontaine/preview/{工坊-1920,夜晚}.png Local/Fontaine/preview/
python3 -I -B examples/fontaine/preview.py Local/Fontaine
```

如需一并演示编辑器，在仓库根目录运行下列命令。它用给定底图绘制三个原生界面，另存一份仅含桌面的主题包。不会读取你的账户、桌面图标或个人窗口。输出包需要一个尚未使用的文件名。

```sh
bash demo/render_app.sh /Applications/景匣.app "" \
  Local/Fontaine/preview/编辑-{动效,热点,外观}.png \
  .build/fontaine/Fontaine.blockskin Local/Fontaine/Fontaine-Studio.scenepack
python3 -I -B examples/fontaine/preview.py Local/Fontaine
```

页面通过相对路径引用本地素材。请将 `Preview.html` 与 `art/`、`login/`、`preview/` 保持在同一目录，使用浏览器直接打开，无需启动服务器。

### 手动体验

首次打开时，页面按本地时间选择静音循环视频。06:00 起播放白昼，16:00 起播放黄昏，19:00 至次日 06:00 播放夜晚。若浏览器限制自动播放，点「播放本地视频」即可。

| 操作 | 效果 |
| --- | --- |
| 0、1、2、3 | 在天空岛切换标题静图、白昼、黄昏和夜晚 |
| 点击天空画面 | 进入桌面预览 |
| H | 显示或隐藏桌面热点 |
| D | 切换昼夜，访达窗口保持打开，同步切换背景和文字配色 |
| 编辑器 | 三张截图齐全时显示，用左右方向键看动效、热点和外观。要修改设置，请在景匣 App 里操作 |
| 桌面实景 | 查看本地渲染的昼间或夜间大图 |
| Esc | 退出导览，或在手动模式返回上一级 |
