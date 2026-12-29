# 景匣 ScenePack

**把一套桌面设计装进一个文件，在另一台 Mac 上只装想用的部分。**

[下载 1.0](https://github.com/Phyll1s0/blockdesk-themes/releases/tag/v1.0.0) · [互动演示](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Tidal-Radio.html) · [创作 Skill](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/scene-pack.zip) · [格式文档](skills/scene-pack/references/format.md)

![潮汐电台，极光映在海面，灯塔的光束扫过海湾](docs/tidal-radio.gif)

## 先玩一下潮汐电台

下载 [Tidal-Radio.html](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Tidal-Radio.html)，用浏览器打开。点海边小屋看访达，点灯塔看终端，点天线看浏览器。点日月或按 **D** 切换浅色和深色，按 **A** 对比纯色背景。这个单文件演示可以离线运行，所有窗口都是模拟预览，不读取你的文件或更改系统。

| 白天 | 夜晚 |
| --- | --- |
| ![日照下的海湾](demo/art/day.png) | ![夜色里的海湾](demo/art/desktop.png) |

## 在另一台 Mac 上试用

1. 下载 [景匣导入器](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/ScenePack-Mac-arm64.zip) 和 [潮汐电台主题包](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Tidal-Radio.scenepack)。解压应用，直接用它打开 `.scenepack`，无需解压主题。
2. 想试桌面、Dock 和顶栏时，另下载 [湖畔工坊 0.11.0](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Workshop-Mac-arm64.zip)。退出旧工坊，将新应用放在 `/Applications/湖畔工坊.app` 并启动，再打开主题包。常规启动会暂时自动隐藏系统 Dock。只试其他组件可以跳过这一步。
3. 点击组件查看图片和本机检查结果。第一次可以只勾选终端，点「导入所选」，新开一个终端窗口查看。窗口底部的回转箭头可撤销最近一批导入。手动修改过的配置遇到冲突时会保留，请根据提示检查。

预编译版适用于 **Apple Silicon、macOS 14+**，需要 Xcode 命令行工具提供的 Python 3.9+。使用本地签名，尚未通过 Apple 公证。若 Gatekeeper 拦截，建议按下文从源码构建。浏览器演示没有这些要求。

### 有哪些示例

| 下载主题 | 内容 | 适合验证 |
| --- | --- | --- |
| [潮汐电台](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Tidal-Radio.scenepack) | 原创海岸日夜双景、访达、终端、Chrome、10 秒无声动态锁屏 | 一包选五项，体验完整流程 |
| [新艾利都](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/New-Eridu.scenepack) | 妄想天使桌面、面包店访达、Fairy 终端、三张浏览器插画 | 同一作品在不同窗口的构图 |
| [六分街小样](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Sixth-Street.scenepack) | Chrome 与终端 | 不装桌面宿主的两组件组合 |
| [夜行](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/Night-Walk.scenepack) | 一张终端背景与三种颜色 | 最小单组件包 |

后三个是个人使用的非官方同人示例，仅供个人试用。未附第三方游戏录屏、系统备份或个人配置。

### 哪些地方会变

| 组件 | 行为和边界 |
| --- | --- |
| 桌面、Dock、顶栏 | 工坊提供物件热点和自动收起的 Dock。工坊在前台时显示主题顶栏，切到其他应用后保留 macOS 菜单。退出时选「退出并还原系统 Dock」。 |
| 浅色与深色 | 点击设置了 `light` 的物件，可切换 macOS 系统外观。首次需确认并允许“系统事件”自动化。单图主题保持底图，双图随系统变化。需要恢复自动模式时在「系统设置 → 外观」选择「自动」。只导入主题不会切换外观。 |
| 访达 | 当前登录期间显示固定在窗口上的透鼠标背景。保留原生列表和侧栏交互。 |
| Apple 终端 | 从原配置派生新样式，保留字体、shell 和现有会话。 |
| Chrome | 生成标签栏、新标签页和 Google 样式目录。需在浏览器里[分别加载或移除](docs/chrome.md)。 |
| 动态锁屏 | 实验功能，默认不选。仅适配 macOS 15 已下载并联动的「红杉国家公园日出」。替换共享缓存会影响同机使用它的账户，可能被更新还原。写入与恢复分别需要系统授权。密码、FileVault 和闲置时间保持不变。 |

## 让 Agent 做一套新主题

下载并解压 [scene-pack.zip](https://github.com/Phyll1s0/blockdesk-themes/releases/download/v1.0.0/scene-pack.zip)，把整个 `scene-pack` 文件夹放到 `~/.codex/skills/`，在新会话里调用。这个压缩包包含脚本和模板，不依赖原作者的电脑。

> 用 $scene-pack 做一套原神主题。桌面、终端和浏览器各有自己的构图，打成一个包，先预览，不安装。

只给作品名时，Skill 会按[选角流程](skills/scene-pack/references/casting.md)查近期人气、跨版本知名度和官方造型，主动选人。若要游戏原版登录画面，则[先找原片或实机录制](skills/scene-pack/references/login.md)，缺片源时明确说明。桌面会分别检查 Dock、普通顶栏和刘海屏顶栏。

## 开发与打包

`.scenepack` 是一个有清单和文件摘要的 ZIP。包中只有数据，导入逻辑由本机提供。摘要用于检测内容是否损坏，不能证明作者身份。请只导入可信来源的包。

从源码根目录执行，构建和检查不会应用主题。每次构建使用新目录。

```sh
bash pack/build.sh "$PWD/.build/importer"
bash build.sh "$PWD/.build/desktop"
python3 -B pack/pack.py create night.scenepack --id night --name 夜色 --terminal demo/art/terminal.png
python3 -B pack/pack.py check night.scenepack
python3 -B pack/pack.py plan night.scenepack
```

在支持硬件 HEVC 编码的 Mac 上，运行 `bash demo/build.sh` 可从仓库素材重建完整演示。只需网页时运行 `python3 demo/build_preview.py .build/Tidal-Radio.html`。

[导入与回退](pack/README.md) · [Skill 源码](skills/scene-pack/SKILL.md) · [JSON Schema](skills/scene-pack/references/manifest.schema.json) · [海岸绘制代码](demo/harbor/Harbor.swift) · [旧版工具和卸载方法](docs/legacy-workshop.md)

## 许可

[MIT](LICENSE) 适用于本项目可授权的代码、文档与原创潮汐电台素材。第三方角色、商标和应用图标归各自权利人所有。项目与相关游戏官方无关联。
