# 景匣 ScenePack 文件格式

景匣 1.8.4 可以把这里的 v1 至 v3 包用作 v4 或 v5 的底包。分时背景和布局见[图鉴与清单示例](worlds.md)。

`.scenepack` 是带清单和摘要的 ZIP。景匣 1.7 读取 v1、v2、v3。组件之间独立，同一组件里的必需素材要齐全。新建文件夹时用[创作指南](guide.md)里的短文件名，打包器会转换成下表中的内部路径。

| 组件键 | 包内相对路径 | 可以省略什么 |
| --- | --- | --- |
| desktop | `desktop/scene.json` | 可只放一张日图。内嵌图片、热点和材质合计最多 16 MiB |
| bars | `desktop/bars.json`、`desktop/bar-图案名.png` | 每个位置和时段都能单独提供。见[上下栏](artwork.md) |
| finder | `finder/window.png`、`finder/window-dark.png` | 可省略深色图，使用自适应着色。双图写 `{"dark":true}` |
| items | `finder/items.json`、`finder/icon-类型.png` | 可只写标签或颜色，无需图片。见[文件外观](items.md) |
| terminal | `terminal/background.png` | `fg`、`bg`、`cursor` 均可选，格式为 `#RRGGBB` |
| chrome | `chrome/1.png` 至 `chrome/3.png` | 最少一张，`images` 省略时为 1。可提供五色 `palette` |
| apps | `apps/palette.json` | 只带通用日夜两组颜色也可以。编辑器、阅读器、终端的局部调整可选。见[应用配色](applications.md) |
| lock | `lock/aerial.mov` 或 `lock/aerial.mp4` | 锁屏循环，独立于解锁。详见[两段视频](login.md) |
| entry | `entry/clip.mov` 或 `entry/clip.mp4` | 解锁后一次，可选登录后复用。不会自动开启登录项 |

## 从一张图开始

以下命令在已解压的创作 Skill 目录内运行。源码和发行版都从 Skill 目录调用 `scripts/scene.py`。需要 Python 3.9 或更高版本。预览原生设置和编码锁屏视频需要 Mac 及 Xcode 命令行工具。

```sh
python3 scripts/scene.py create evening.scenepack --id evening --name 暮色 --terminal night.png --license local-only
python3 scripts/scene.py check evening.scenepack
python3 scripts/scene.py unpack evening.scenepack evening
python3 scripts/scene.py build evening evening-rebuilt.scenepack
python3 scripts/scene.py plan evening-rebuilt.scenepack
```

`create` 根据提供的素材生成清单，`unpack` 输出可编辑目录。替换素材后用 `build` 自动重算摘要。省略的组件不参与安装，重建时清单外的文件不会打进包。输出路径必须是新文件或新目录。

最小项目只需一张 `terminal/background.png` 和下面这份源清单。打包器会补齐 `files`。

```json
{
  "format": "scene.pack/1",
  "id": "evening",
  "version": "1.0.0",
  "name": "暮色",
  "license": "local-only",
  "components": {
    "terminal": {"fg": "#E0E8F4", "bg": "#090E1A", "cursor": "#8FCAFF"}
  }
}
```

## v3 源清单示例

```json
{
  "format": "scene.pack/3",
  "id": "harbor-evening",
  "name": "傍晚的港口",
  "version": "1.0.0",
  "license": "local-only",
  "components": {
    "bars": {"art":["dock","home","home-dark","top"]},
    "items": {"icons":["folder"]},
    "lock": {"container":"mp4"},
    "entry": {"container":"mov","events":["unlock"]}
  }
}
```

示例只改上下栏、所选访达文件、锁屏和解锁。可以删掉任何不需要的组件。图片名列表按字典序去重，需和相应配置一致。只有数值设置的 bars 或不带自定义图的 items 直接写 `{}`。entry 的 events 也可以是 `["unlock","login"]`，登录和解锁复用同一条片段。没有开机验证前的播放事件。

- v1 沿用旧 desktop、finder、terminal、chrome 和分层 HEVC MOV 锁屏。v2 额外要求 apps。v3 支持所有组件的任意非空子集，包括单独的图案、真实文件外观、普通无声横屏视频和解锁片。制作端尽量输出能够完整表达选择的早期格式。带 v3 特性的文件用景匣 1.7 以上打开。
- `lock: {}` 专用于带时间层和切换点的 10 位 HEVC MOV。普通片段必须给出容器。macOS 27 设置动态墙纸时可生成适合系统的副本。支持的大小、应用方式和旧系统限制见[视频说明](login.md)。
- 常规横图使用单帧 PNG，宽 640–6144、高 360–4096，宽高比 1–3，最多 1600 万像素。外部背景图每张最多 12 MiB。图标和横幅有各自的尺寸限制。Chrome 的图从 1 开始连续编号，首图用作主题，全部用于新标签页，Google 优先用第二张。浏览器内另行确认加载。

## 分发约定

检查[分发清单](manifest.schema.json)、[日夜配色](palette.schema.json)、[上下栏](bars.schema.json)和[文件规则](items.schema.json)。这些结构能提前发现选项拼写错误。最后运行 `check`，核对真实文件、清单对应关系、像素、视频、大小和摘要。

- 根目录只放 `manifest.json` 及组件目录。清单上限 64 KiB，UTF-8 JSON，不允许重复键。id 长度 1–48，以小写字母开头，可含小写字母、数字和连字符。version 用三段数字，每段 0–99999，无前导零。name 最多 36 字符，可选 author 和 license 各最多 96 字符。只分享能分发的内容。
- 生成的 files 表包含每份素材的逻辑路径、bytes 和小写十六进制 sha256。清单不为自己计算摘要。校验可发现损坏，发布者身份另行核实。拒绝链接、加密、重复文件名、额外目录项、未声明的文件和包外路径。整包小于 850 MiB。只包含静态数据。程序、扩展逻辑、路径、命令和授权都留在本机。
- v2 和 v3 可以对桌面 JSON 使用 DEFLATE。PNG、视频和其他成员按原字节保存。重复图片通过 aliases 映射到实际存在的同一张 PNG。两条逻辑路径都列在 files 里，不能多层引用。解包时还原成独立文件，编辑后重新打包会再核对一次。

## 另存和修改

`share` 默认 `--mode clip`，保留约 15 秒的锁屏原画。可指定 `--seconds 2` 到 `--seconds 600`。解锁片和图片完整保留。原片较短时不裁。用 `--mode full` 保留完整视频，`--mode lite` 去掉视频，`--mode colors` 只留配色。用 `upgrade` 为旧包添加日夜应用配色，默认保留整段视频。都只在本机另存新文件。

- 传 `--bars`、`--items`、`--entry` 或 `--lock` 可替换对应的整个组件。需要保留同组件已有图层时，先 `unpack`，将要保留的 PNG 和新图合并后再建包。去掉组件分别用 `--no-bars`、`--no-items`、`--no-entry`、`--no-lock`。
- `--desktop-edits 同一主题.blockskin` 会核对主题名和原图，只合并热点、材质、配色和动效等设计。可选 `--sync-colors` 同步深色桌面、Chrome 和终端颜色。这两项默认关闭。原有使用范围保持不变。

## 可选的桌面日夜切换

景匣的内置桌面兼容早期湖畔工坊 0.11.0 的双图格式。`desktop/scene.json` 的 `embedded` 场景可在白天 `png` 旁添加 `nightPng`。两项都是 Base64 静态 PNG，像素尺寸相同、画面不同，共用调色板和热点，整个 JSON 仍须不超过 16 MiB。双图至少要有一个 `light` 动作。新主题的提灯默认只切换桌面，旧版已使用的桌面会保留原有行为。若在编辑器取消「点灯只切换景匣桌面」，且桌面外观设为跟随系统，点灯可能调用“系统事件”并修改系统外观。首次使用时需要确认。导入或预览本身不会更改系统外观。

## 1.3 桌面设计

Mac 1.8.3 增加 `menu` 热点动作。点中矩形会打开主菜单，按 Esc 可收起。它不要求额外的应用权限。名片和分时近景见[主菜单外观](worlds.md#给主菜单换一张近景)。

可选的 `appearance` 位于 `desktop/scene.json` 顶层，与 `material`、`palette` 和 `hotspots` 并列。省略时使用默认值。提供时需要以下完整结构。

```json
{
  "enabled": true,
  "dockSize": 0,
  "tuning": {
    "look": "auto",
    "style": "bubbles",
    "density": 1.35,
    "speed": 0.85,
    "ripple": true,
    "glow": true
  }
}
```

- `dockSize` 是 0、42、52、62、72 之一，0 跟随系统图标大小。`look` 可用 `auto`、`day`、`night`，`style` 可用 `mixed`、`stars`、`bubbles`。
- 密度范围 0.25–2，速度范围 0.5–2。动态总开关、涟漪和灯光均为布尔值。
- 热点使用原图左上角为原点的 `[x,y,w,h]`。宽高至少 0.01，不得重叠、越界。每张桌面有 1 到 16 个热点。双图至少保留一个 `light`。
- 景匣按桌面原始文件的内容摘要保存本机编辑记录。换路径、撤销后重装同一桌面能找回设置。修改原始文件后形成另一份记录。1.2 的全局动效只迁移给升级时使用的桌面。
- 「导出桌面包」输出桌面及其已保存的上下栏素材，按仅供自用处理。兼容旧导入器时可在源目录去掉该字段并重建。系统外观联动、锁屏头像、授权、登录项、备份均不随设计导出。

## 应用和撤销

先执行 `plan`，可选 `ready` 和 `same` 项，后者记住选择但跳过重复写入，`manual` 需先完成人工步骤，`blocked` 表示当前环境不支持或无法确认安全状态。Chrome 的同款判断只代表本机素材或导出目录匹配。景匣 1.1 可从导入记录继续安装，按需拖入单项或用「协助加载」。仅在用户确认后通过辅助功能读取当前 Chrome 的扩展诊断页核对启用状态。使用 `chrome-verify` 加导出标识可复核本地目录，不会访问浏览器。

```sh
python3 scripts/scene.py apply evening.scenepack --only terminal
python3 scripts/scene.py history
python3 scripts/scene.py undo 事务编号
```

导入时独立创建私有记录，位置在 `~/Library/Application Support/Blockdesk Workshop/Packs/transactions`，不要打包、清理或分享。按从新到旧的顺序撤销。中途失败会尝试按相反顺序恢复。若后续用户手动改动过，保留当前状态，检查反馈。

macOS 27 的景匣 1.7 导入页显示「动态锁屏」，默认不勾选。选中后，为当前账户设置航拍墙纸，按锁屏键即可播放。若原本使用独立屏保，保留它的选项和计时。景匣会保留原目录与设置，检查对应播放器是否已经打开视频。未公开的系统格式改变、独立空间有不同设置或本次加载失败时，查看应用提示。

```sh
python3 scripts/scene.py plan 带锁屏的主题.scenepack --native-lock --only lock
python3 scripts/scene.py apply 带锁屏的主题.scenepack --native-lock --only lock
python3 scripts/scene.py wallpaper status
```

使用带时间层的 10 位 HEVC MOV 时，命令行 `--only lock` 省略 `--native-lock` 可在 macOS 27 安装独立屏保。普通无声视频请加 `--native-lock` 使用动态墙纸。用本机工具和景匣自带模板生成当前用户的独立屏保，保留当前选择和计时。在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」选择后才生效。撤销只移走本次安装且未经修改的屏保。

macOS 15 的原生锁屏会改动本机共享的「红杉国家公园日出」航拍缓存，系统更新可能覆盖。先在系统设置中下载该项，并开启「显示为墙纸」和「在所有空间中显示」。只在用户明确选中锁屏且需要写入时，经终端交给本机 sudo 授权一次，仅让系统 install 以管理员身份写入已核对的视频。回退也是独立的系统写操作。不要以管理员身份运行整个导入器。此项不修改 FileVault、密码验证或闲置时间。
