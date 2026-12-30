# 景匣 · ScenePack 1 和 2

一个 `.scenepack` 是一份标准 ZIP。旧包使用 STORE。新版只对内嵌了图片的 desktop/scene.json 使用 DEFLATE，其他成员用 STORE。根目录有 UTF-8 的 `manifest.json` 和清单中列出的素材。图片、分层视频本身已有压缩，避免导入时再次解压。包里没有安装命令、密码、绝对路径、系统备份或浏览器扩展代码。默认只处理本地文件。规范与区域语言无关，当前导入器适配 macOS。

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

## 可选组件

```text
manifest.json
desktop/scene.json
finder/window.png
finder/window-dark.png
terminal/background.png
chrome/1.png
chrome/2.png
chrome/3.png
apps/palette.json
lock/aerial.mov
```

每个组件独立可选，至少保留一个。删除组件时删除相应清单键，再次打包。未定义的键和组件一律拒绝。使用静态横向 PNG，宽 640–6144，高 360–4096，宽高比 1–3，上限 1600 万像素与 12 MiB。文件名必须与上面一致。

| 键 | 清单中的值 | 实际效果 |
|---|---|---|
| apps | `{}` | 新版的 `apps/palette.json`，不超过 16 KiB。只含日夜颜色和用途差异，见[应用配色](applications.md)。 |
| desktop | `{}` | 兼容既有 `.blockskin` 的 UTF-8 JSON。文件上限 16 MiB。包含材质、五色面板、交互区域及内嵌图片。景匣 1.2 自带桌面和 Dock，导入时可启动桌面。 |
| finder | `{}` 或 `{"dark":true}` | 背景随窗口移动，鼠标操作仍由访达处理。单图随外观调整色调和透明度。双图在外观变化时切换。换图时会暂停原来的访达街景，撤销可恢复。组件只在本次登录有效。 |
| terminal | `{}` 或示例中的一至三种颜色 | 背景图和 `#RRGGBB` 色值。省略色值时采用上面三项默认值。导入时从本机原有配置派生，保留字体和 shell，只影响新窗口。 |
| chrome | `{"images": 3}` | 接收连续编号的 1–3 张图，缺省 1。第一张给主题和新标签页，第二张给轮播和 Google，第三张参加轮播。可附 `palette`，键为 base、surface、accent、signal、ink，五项均为 `#RRGGBB`。由导入器生成本地文件，需在 Chrome 确认加载。 |
| lock | `{}` | 单轨无声、横向无旋转的 10 位 HEVC QuickTime MOV，必须有完整时间层和切换点。1–600 秒、12–240 fps、宽 640–4096、高 360–2304，最多 768 MiB。macOS 15 使用已准备好的指定航拍，macOS 27 的景匣 1.4 可把它设为动态墙纸，也可用命令行单独安装空闲屏保。 |

使用 `swift scripts/encode.swift source.mp4 ready.mov 1` 将有权使用的本地单轨无声横屏视频转为分层 MOV。数字是总播放轮数。创作工具按视频时间戳编码，检查帧的 HEVC 时间层。普通视频仅仅改后缀或转为无分层 HEVC 会在解锁减速时失败。视频缩短能省空间，不能保证缩短 macOS 自己的过渡。

## 访达浅色和深色背景

用 `--finder light.png` 提供浅色图，选配 `--finder-dark dark.png`。景匣 1.2 起支持访达双图。打包器只在提供第二张图时写入 `finder/window-dark.png` 和 `components.finder.dark`，值为 `true`。每张 PNG 分别适用 12 MiB 上限。两图构图相近时，切换外观能让画面中的物件留在原位。需要兼容 1.2 前的导入器时只传 `--finder`。新版导入器读取单图旧包时会自动适配两种外观，无需重打包。

## 分发约定

[清单 JSON Schema](manifest.schema.json) 描述分发清单。有 apps 的包标记 `scene.pack/2`，无 apps 的旧包仍用 `scene.pack/1`。`id` 用小写字母开头，可含数字和连字符，限 48 字符。`version` 采用三段数字，单段 0–99999，不补前导零。`name` 最多 36 字符。可选 `author` 和 `license` 各不超过 96 字符。未确认可再分发的素材使用 `local-only`，未经授权不发布。

`files` 按相对路径记录每份素材的 `bytes` 整数和 `sha256` 小写十六进制字符串。清单不为自己计算摘要。拒绝重复文件名、重复 JSON 键、路径别名、未声明的文件、链接、加密项、额外目录项或大小不符。清单上限 64 KiB，整包小于 850 MiB。摘要可发现文件损坏，无法证明发布者身份。分享前另外检查图片中的私人信息和资源授权。

### 新版如何缩小文件

`design`、`create --apps`、`create --auto-apps` 以及 `upgrade` 和 `share` 会生成 v2。主图和热点仍在桌面 JSON 中，v1 的查验规则和原包内容保持不变。v2 支持只有配色的包。景匣 1.5 或更早的版本只能读 v1。

新版的可选 `aliases` 表把重复的 PNG 路径指向包内已有的 PNG。例如 `{"terminal/background.png":"finder/window.png"}`。两者都列在 files 中，字节数和摘要相同，ZIP 里只存一次。只允许固定清单里的图片，不允许指向别名、脚本、包外路径或 URL。解包时还原为独立的图，重建时重新算共享关系。编辑其中一张不会改变另一张。

`share` 默认去掉锁屏视频，保留其他组件。加 `--mode colors` 只带名称、版本、署名、使用范围和色板。加 `--mode full` 保留所有组件。原包不变，三种模式都只另存本地文件，都会重新读回并检查。`local-only` 不会自动变成可公开发布的许可。

日常分享或完整主题可以额外带上同一套画面的编辑。`--desktop-edits 文件.blockskin` 核对桌面名、场景和日夜原图，只合并其热点、材质、配色和动效。可以使用编辑器导出包内的 desktop/scene.json 作为输入。`--sync-colors` 让桌面与 Chrome 沿用通用深色，终端采用终端专用深色。两项同时选时，后者决定最终颜色。这两项默认关闭，不适用于只含配色的导出。

## 可选的桌面日夜切换

景匣的内置桌面兼容早期湖畔工坊 0.11.0 的双图格式。`desktop/scene.json` 的 `embedded` 场景可在白天 `png` 旁添加 `nightPng`。两项都是 Base64 静态 PNG，像素尺寸相同、画面不同，共用调色板和热点，整个 JSON 仍须不超过 16 MiB。双图至少要有一个 `light` 动作。新主题的提灯默认只切换桌面，旧版已使用的桌面会保留原有行为。若在编辑器取消「点灯只切换景匣桌面」，且桌面外观设为跟随系统，点灯可能调用“系统事件”并修改系统外观。首次使用时需要确认。导入或预览本身不会更改系统外观。

## 1.3 桌面设计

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
- 「导出桌面包」输出含 `appearance` 的单组件包，按仅供自用处理。兼容旧导入器时可在源目录去掉该字段并重建。系统外观联动、锁屏头像、授权、登录项、备份均不随设计导出。

## 应用和撤销

先执行 `plan`，可选 `ready` 和 `same` 项，后者记住选择但跳过重复写入，`manual` 需先完成人工步骤，`blocked` 表示当前环境不支持或无法确认安全状态。Chrome 的同款判断只代表本机素材或导出目录匹配。景匣 1.1 可从导入记录继续安装，按需拖入单项或用「协助加载」。仅在用户确认后通过辅助功能读取当前 Chrome 的扩展诊断页核对启用状态。使用 `chrome-verify` 加导出标识可复核本地目录，不会访问浏览器。

```sh
python3 scripts/scene.py apply evening.scenepack --only terminal
python3 scripts/scene.py history
python3 scripts/scene.py undo 事务编号
```

导入时独立创建私有记录，位置在 `~/Library/Application Support/Blockdesk Workshop/Packs/transactions`，不要打包、清理或分享。按从新到旧的顺序撤销。中途失败会尝试按相反顺序恢复。若后续用户手动改动过，保留当前状态，检查反馈。

macOS 27 的景匣 1.4 导入页显示「锁屏动画」，默认不勾选。选中后，为当前账户设置航拍墙纸，按锁屏键即可播放。若原本使用独立屏保，保留它的选项和计时。景匣会保留原目录与设置，检查对应播放器是否已经打开视频。未公开的系统格式改变、独立空间有不同设置或本次加载失败时，查看应用提示。

```sh
python3 scripts/scene.py plan evening.scenepack --native-lock --only lock
python3 scripts/scene.py apply evening.scenepack --native-lock --only lock
python3 scripts/scene.py wallpaper status
```

命令行的 `--only lock` 省略 `--native-lock` 时，macOS 27 仍走独立屏保安装流程。用本机工具和景匣自带模板生成当前用户的独立屏保，保留当前选择和计时。在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」选择后才生效。撤销只移走本次安装且未经修改的屏保。

macOS 15 的原生锁屏会改动本机共享的「红杉国家公园日出」航拍缓存，系统更新可能覆盖。先在系统设置中下载该项，并开启「显示为墙纸」和「在所有空间中显示」。只在用户明确选中锁屏且需要写入时，经终端交给本机 sudo 授权一次，仅让系统 install 以管理员身份写入已核对的视频。回退也是独立的系统写操作。不要以管理员身份运行整个导入器。此项不修改 FileVault、密码验证或闲置时间。
