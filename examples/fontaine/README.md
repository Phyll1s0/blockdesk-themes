# 原神 · 枫丹幕间

这是一个本地创作示例。主题从用户自己的素材目录构建。仓库只保存热点、配色、构建脚本、离线预览模板和独立屏保源码。游戏画面与人物相关插画不随代码发布。

## 从图片打包

将五张 PNG 放到 `Local/Fontaine/art/`，命名为 `day.png`、`night.png`、`finder.png`、`terminal.png` 和 `chrome.png`。还可以加一张 `finder-dark.png`，让访达在深色模式切到独立的夜景。桌面日夜两图要同尺寸，机位相同。更换构图后在 [zones.json](zones.json) 更新物件范围。每个矩形按左上角横坐标、纵坐标、宽、高填写相对于画布的比例。

| 桌面物件 | 桌面动作 |
| --- | --- |
| 提灯 | 跟随系统时经允许切换系统外观。固定日夜时只切换桌面 |
| 蓝色封面书 | 访达 |
| 巡轨船 | 默认浏览器 |
| 蓝色穹顶 | 终端 |
| 相机 | 照片 |
| 钟楼 | 时钟 |

有可用的无音轨日景视频时，可以先用 `swift pack/encode.swift Local/Fontaine/login/day.mp4 Local/Fontaine/login/sky.mov 1` 生成锁屏素材。没有 `login/sky.mov` 时自动构建四组件包。

在仓库根目录执行以下命令。请用新的输出目录。脚本优先用已安装的 scene-pack 工具，缺少工具时用仓库源码。构建、检查和预览均不会导入。

```sh
mkdir -p .build
bash examples/fontaine/build.sh Local/Fontaine .build/fontaine
```

需要安装时，在景匣中打开生成的 `Fontaine.scenepack`，勾选所需组件。景匣自带桌面和 Dock。Chrome 导出后按[浏览器步骤](../../docs/chrome.md)启用。原生航拍组件只支持已配置对应航拍的 macOS 15。景匣 1.2 可在 macOS 27 安装单段日景屏保。如需分时切换，可选用[独立屏幕保护程序](screensaver/README.md)，不会更改登录验证。

## 本地演示

在本机打开 `Preview.html`，点「自动导览」即可演示。约 38 秒内依次展示分时天空、桌面热点、昼夜访达、终端、Chrome、相册和两张桌面实景。导览后停留在可交互的桌面。随时点「退出导览」或按 Esc 即可接手当前画面。

演示页始终标注「景匣 · 本地演示」。窗口和文件列表都是示例，页面没有密码框，不收集输入，不读取用户文稿，不执行终端命令，也不会应用主题。向他人展示前，请检查本地截图中是否有账号、通知或其他个人信息。只展示有权使用的素材，不要把本地演示目录提交到公开仓库。

### 生成预览页

先用上面的构建命令生成两张桌面实景，生成实景时需要安装景匣。将有权使用的标题页静图保存为 `login/sky.jpg`，三段无音轨屏保素材分别保存为 `login/day.mp4`、`login/dusk.mp4`、`login/night.mp4`。可选的 `art/newtab.png` 用于展示 Chrome 新标签页效果，缺少时展示 Chrome 背景。深色访达优先使用 `art/finder-dark.png`，缺少时调暗原图。

```sh
mkdir -p Local/Fontaine/preview
cp .build/fontaine/preview/{工坊-1920,夜晚}.png Local/Fontaine/preview/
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
| 桌面实景 | 查看本地渲染的昼间或夜间大图 |
| Esc | 退出导览，或在手动模式返回上一级 |
