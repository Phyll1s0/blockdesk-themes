# 原神 · 枫丹幕间

这是一个本地创作示例。主题从用户自己的素材目录构建。仓库只保存热点、配色、构建脚本、离线预览模板和独立屏保源码。游戏画面与人物相关插画不随代码发布。

## 只试配色

[下载「枫丹 · 湖光」配色包](https://github.com/Phyll1s0/scene-pack/releases/download/v1.6.0/Fontaine-Colors.scenepack)，用景匣 1.6 打开。通用配色取湖水的青蓝和路灯的金色，终端背景更深，阅读模式偏暖。可以直接点「配色与应用」预览，选择想适配的软件。

这份示例只用了[颜色数值](palette.json)。没有图片、视频或安装指令，也可以从仓库根目录自行生成。

```sh
python3 -B skills/scene-pack/scripts/scene.py design Fontaine-Colors.scenepack \
  --id fontaine-colors --name '枫丹 · 湖光' --palette examples/fontaine/palette.json \
  --version 1.6.0 --license MIT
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

有可用的无音轨日景视频时，可以先用 `swift pack/encode.swift Local/Fontaine/login/day.mp4 Local/Fontaine/login/sky.mov 1` 生成锁屏素材。没有 `login/sky.mov` 时构建桌面、访达、终端、Chrome 和应用配色五项。包含视频时还会另存无视频版。两种情况都生成一份仅配色的本地副本。

在仓库根目录执行以下命令。请用新的输出目录。脚本默认用仓库中的打包工具。若要测试与景匣 1.6 配套的 Skill，可先设置 `SCENE_PACK_SKILL="$HOME/.codex/skills/scene-pack"`。构建、检查和预览均不会导入。

```sh
mkdir -p .build
bash examples/fontaine/build.sh Local/Fontaine .build/fontaine
```

需要安装时，在景匣中打开生成的 `Fontaine.scenepack`，勾选所需组件。景匣自带桌面和 Dock。Chrome 导出后按[浏览器步骤](../../docs/chrome.md)启用。在 macOS 27 上，用景匣 1.6 或更新版本勾选「锁屏动画」，按锁屏键就能看到包里的视频。此项会同时更换当前账户的系统墙纸。

白昼、黄昏、夜晚三段都有时，从「自动化与锁屏 → 更换 → 选择视频」一次加入三段，点缩略图选定按锁屏键时看的那一段。也可以用下面的命令把三段加入图库，先用夜晚。

```sh
scenepack wallpaper add --clip 白昼 login/day.mp4 --clip 黄昏 login/dusk.mp4 --clip 夜晚 login/night.mp4 --pick 3
```

想在解锁后看门打开，先点「解锁开门」旁的「预览」。这里用的是景匣自己绘制的门。景匣 1.5 可以用你自己的横向录屏。先选定夜晚，点「选视频」，截取开门的 0.5 到 6 秒，保存后再预览。白昼和黄昏可以单独设置。喜欢再开开关。想让空闲屏保随时间变化，可选用[独立屏幕保护程序](screensaver/README.md)。这些设置都保留系统验证。

## 在景匣里调枫丹

打开生成的包，在「桌面与 Dock」下点「编辑这套桌面」。如果已经在用枫丹，在首页点「编辑桌面」即可。

- **动效** 从[枫丹的气泡参数](appearance.json)开始。密度 135%，速度 85%，跟随系统日夜。可和[海湾的星光](../../demo/harbor/appearance.json)对比。
- **热点** 拖动钟楼、提灯或桌上的书，拉动四角调范围。切到「本机裁切」，再点「测试点击」。点提灯只预览日夜，点书本只显示访达动作。原始坐标在 [zones.json](zones.json)。
- **外观** 拿蓝色面板和金色灯光作对照，换 Dock 风格，检查顶栏的文字对比度。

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
