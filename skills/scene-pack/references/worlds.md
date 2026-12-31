# 把应用摆进主题

先在景匣首页点「应用图鉴」。如果桌面正在运行，也可以点 Dock 的方格，或按 ⌃⌥A。点主题名，选一套试试。把本地 `.scenepack` 拖进图鉴，可以直接看这套主题如何摆放本机应用。

- 直接输入应用名，按回车打开。方向键选择，滚轮或翻页键换页，⌘F 聚焦搜索。按 Esc 先清空搜索，再逐层返回。按 ⌘W 关闭图鉴。
- 点「快捷」按轮盘编号排，空位留在原处。接下来是正在运行的应用，其余按名称排。「运行」把已打开的应用放前面。「类别」依次列出创作、交流和工具。「名称」按本机名称自然排序。每套主题单独记住选择。排序只影响图鉴，轮盘、常用栏和 Dock 的位置保持原样。
- 右键应用或按空格，把它放进快捷轮盘。右键快捷栏的图标就能移出。每个主题有八个位置。图鉴打开时，用 ⌘1 到 ⌘8 启动对应应用。
- 点主题名旁的箭头，或按 ⌘[ 和 ⌘]，轮流试用本机主题和内置示例。日月按钮预览时段。点时钟回到自动模式。
- **仅换桌面**只切换景匣的桌面、图鉴和包里带的主题栏。首次确认时可以勾选以后直接切换。在同一个窗口可撤销刚才的切换。在「主题组件」中查看包内有哪几项。点「选择组件」再选访达、终端、应用配色、浏览器或视频。快速切换保留已记住的完整选择。有这类记录时可点「按上次选择」，景匣会先检查可用性，再列出本次变化。文件目标不纳入重放。
- 要让图鉴在验证成功后出现，打开「自动化与锁屏 → 自动展开应用图鉴」。首次安装默认手动打开。登录后展开需要开启「登录后自动启动」。锁屏期间景匣不显示图鉴，只有登录或解锁完成后才出现。有开门片段时图鉴在它下面准备好。启用「减弱动态效果」后，图鉴仍能打开。
- 想只关自动展开，选「仅手动打开」。想停用整套效果，点首页「恢复原貌」。后者也会停用景匣的登录自启动。文件和主题库保留。

## 联动入口和地图

在 Mac 景匣 1.9 及以上，v4 外层可以给出以下建议。这是清单片段，合并进已有的 `manifest.json`，把图片放进相应的 `assets/` 目录。外层和底包都要有桌面。生成后用 `check` 和 `world` 读回。

```json
{
  "setup": {"mode": "workspace", "start": "scene"},
  "components": {
    "desktop": {},
    "launcher": {
      "assets": {"map": "assets/harbor.png"},
      "variants": {
        "night": {"assets": {"map": "assets/harbor-night.png"}}
      }
    }
  }
}
```

- `setup` 可省略。写了就只允许 `mode` 和 `start`。用 `scene` 先看场景，用 `inventory` 先看图鉴。本机设置过的入口优先。建议只负责预选，打开文件不修改电脑。包里没有权限、密码、应用列表、个人文件路径或脚本。
- `map` 只用在启动器。建议用正方形 PNG，画地形即可。指针和物件位置会随本机操作绘制。缺图时使用内置地形。四时段可以分别配置，背景、菜单、地图要对齐同一个场景。旧版不认识这两个可选字段，给它制包时同时去掉声明和不再使用的文件。
- 双击包，在导入页点「联动换装」。在场景点主题名，选「切换到…」即可按这台 Mac 保存的选择切换。只想看图选「仅预览」。选择「暂停外观」后按「恢复联动」回来。[联动与关闭命令](applications.md#切换和关闭)。

## 让菜单和背包一起换

同一台 Mac，海港主题可以从左边展开菜单，车站主题可以在底部排一行入口。景匣 1.10 起，v4、v5 的外层 `manifest.json` 都能写 `interface`。包内要有 `desktop` 和 `launcher`。只改一个页面也行，例如只写 `"interface":{"inventory":"storage"}`。省略的页面使用这份主题自己的常规布局，不沿用上一套的选择。

下面两项放在外层，与 `components` 同级。第一项建议打开场景，第二项选择各个页面的画法。

```json
{
  "setup": {"mode":"workspace", "start":"scene"},
  "interface": {
    "scene": "transit",
    "menu": "broadcast",
    "inventory": "storage",
    "rail": "rack",
    "wheel": "segments",
    "channel": "07",
    "entry": {"effect":"tuner", "durationMs":1150, "events":["switch","unlock"]}
  }
}
```

| 写入的字段 | 在 Mac 上从哪里看 | 构图建议 |
| --- | --- | --- |
| `scene: transit` | 进入场景。地图在右上，时段和名称在左上 | 画面中心放可点击的物件。用同一机位画四个时段，再逐张检查热点 |
| `menu: broadcast` | 场景里按 Esc，或点 `menu` 热点。再按 Esc 返回 | 菜单近景的主角留在中间偏左。底边和右侧留给操作入口与三张卡片 |
| `inventory: storage` | 按 B 打开仓库。左侧分类，中间每页 40 格，右侧查看当前应用 | `launcher.overlay` 放印花底图。上下边缘可以画醒目的票根或标识，中间降低对比 |
| `rail: rack` | 在场景旁切换常用应用。是否跟进其他窗口由本机决定 | 使用真实应用图标，前四格取自本机轮盘 |
| `wheel: segments` | 按 Tab，选八个扇区之一。空位可以添加应用 | 用可辨认的图标。轮盘和原生 Dock 各自保存 |
| `channel` | 菜单、仓库和调频画面上的频道号 | 两个 ASCII 数字组成的字符串。单独写频道号没有可显示的页面 |
| `entry` | 切进这套主题或系统解锁后，短暂播放电视调频画面 | `effect` 目前只接受 `tuner`。时长 500 至 1800 毫秒。事件可选其一或同时使用，不可重复 |

`launcher.assets` 里的 `icon` 是小徽记，`map` 是地图，`thumbnail` 是卡片画面。近景放进 `launcher.variants.<时段>.assets.background`。高亮、指示和返回色分别来自 `launcher.style.colors` 中的 `accent`、`indicator` 和 `border`。想沿用 Mac 应用图标，在底包的 `bars.json` 设 `"appIcons":"system"`。

`switch` 只在真正换到这套桌面时触发。改时段、预览或重复启用同一套都不会重播。`unlock` 在系统验证结束后生效。两者都服从这台 Mac 的开门开关、动效和节能设置。它们不会覆盖个人视频、改变系统锁屏或接管密码框。切回没有指定该效果的主题，景匣继续使用本机原来的解锁选项。

验收时，先运行 `check`，再查看 `world` 输出的 `roles`。用景匣打开文件，分别按 Esc、B、Tab。切回另一套，再换回来，检查菜单位置、图标、地图、轮盘和进入效果。要给读者看实测结果，分别记录预览、实际切换和真实解锁。

## 把操作放回画面

点图鉴里的场景按钮。按 B 打开全部应用，按 Esc 返回。点向导或在场景按 Esc 打开左侧主菜单，再按 Esc 收起。M 看地图，Tab 看八个快捷位，H 暂时隐藏界面，⌘F 搜索。方向键可选择物件，按 F 或回车使用。Esc 逐层返回。想让一个主题记住场景入口，点它的名字，勾选「这套主题先进入场景」。没有勾选时仍先显示完整图鉴。

场景直接读取桌面的热点。把 `folder` 标在桌上的手册，`camera` 标在相机，`compass` 标在出航的小船。坐标以未裁切图像的左上角为原点。给人物、海面等主体留空间。平时不显示标记，移上去才提示用途。方向键也能选中物件，地图右侧会列出所有动作。灯光在这里切换时段预览，不改变全机外观。按 M 点时钟即可回到桌面所用的时段。用「编辑桌面」移动热点后，重新打开图鉴查看。

## 编辑轮盘和桌面

按 Tab 后点「＋」添加应用。要替换已有应用，右键点它，或点「编辑轮盘」再选位置。输入名称或点搜索结果就能保存，Esc 取消。两个有应用的位置可以互换，点「清空这一格」后其他位置保持原样。每套主题单独保存，换回它就能看到原来的排列。

点主菜单名片上的铅笔。界面默认「紧凑」，可以调成「小」或「原尺寸」。桌面上的场景控件默认跟随「这套主题先进入场景」，也能在这里单独关闭。即使图鉴窗口已关闭，桌面上的应用入口仍能使用。当前应用有键盘焦点时，Esc、B、Tab 仍由那个应用处理。

如果工作时也需要快捷入口，在主题名菜单打开「在其他应用右侧保留常用栏」。右侧使用本主题第 1 至 4 格，空位不会被后面的应用挤占，点上方箭头回到场景，下方箭头收起。收起状态按主题保存。检查切去应用后是否仍可点击，回到场景后不要显示两组。

底部 Dock 可以在景匣菜单栏徽记的「Dock 与显示器」中选择与 Mac 双向同步。这个开关影响整个账户。只有用户明确想同步固定和排序时才开启。首次读取系统排列，之后手动修改可写回 Mac。关闭同步会用回独立列表。退出后仍有图标时先看是否固定，想一起去掉可选「退出并从两个 Dock 移除」。保存提示和取消退出都交给应用处理，不强退。不要为制作或试用主题改动系统固定项。

如果想在应用关闭后继续逛，点主题名，打开「关闭或最小化最后一个窗口后回到场景」。没有手动改过时，它跟随「这套主题先进入场景」。主动切去其他应用会取消本次返回。按 ⌃⌥A 可随时手动回来。这些偏好只留在当前账户，不能通过主题包要求开启。

做四个时段的图时，固定机位、人物和物件轮廓。比如路灯在画面左边、船在河里、箱子在石板路边，换了夜景，三个位置仍然要能点到。用原始像素和归一化坐标核对。留出左上角的地图、右侧常用应用和右下角的轮盘。用整屏底图对齐场景，在 Mac 菜单栏上下检查轮廓是否连续。不要再画第二条菜单或给物件烙上菱形图标。被裁掉的物件仍能从场景地图访问。

在场景里点灯光或用地图试时段只影响本次预览。在实际桌面上点灯光可能会固定时段。右键景匣桌面选「按主题时间自动换景」可恢复时刻表，也能运行 `scenepack tune --look auto`。先确认正在编辑的是想改的主题。

## 一套图案，多处使用

已有 v1 到 v3 包只要带桌面，就能进入图鉴。先调好背景和图标，尽量把最想让人看到的景物放在画面右上方，左侧留给应用格。以港口为例，可以把手提灯画成徽记，把罗盘画成浏览器按钮，把航海日志画成备忘录。用 `bar-plate.png` 给其他软件配一个通用底座，再补深色版。逐个软件的定义和图片尺寸见[主题栏图案](artwork.md)。

图鉴优先找 `app.<小写 bundle id>`，再找浏览器、编辑器、终端等通用图标。没有图案时使用本机图标。方块主题可以在 `app-icons` 声明 `shape: pixel`，让景匣为常见应用补上像素图案。设计者提供的专用图标优先。图标只在景匣里显示。启动目标来自本机扫描，并在启动前核对。用户的应用路径、快捷栏、自动启动偏好和授权不会写进主题包。

## 给旧包加四个时段

要同时照顾 Mac 和 Linux，沿用 `.scenepack` 扩展名。把一份已有的 v1–v3 包改名为 `base.scenepack` 放进新目录 `岛屿`，新建 `岛屿/manifest.json`。以下例子可以直接打包，不需要额外的图片。

```json
{
  "format": "scene.pack/4",
  "id": "island",
  "name": "岛屿",
  "version": "1.0.0",
  "base": "base.scenepack",
  "phases": {"dawn":"05:30","day":"08:00","dusk":"17:00","night":"20:00"},
  "components": {
    "launcher": {
      "style": {"layout":"grid","shape":"pixel","font":"pixel","spacing":12,"colors":{"border":"accent"}},
      "variants": {
        "dawn":{"style":{"colors":{"indicator":"#F8CB94"}}},
        "day":{"style":{"colors":{"indicator":"#8DE6CF"}}},
        "dusk":{"style":{"colors":{"indicator":"#F09B82"}}},
        "night":{"style":{"colors":{"indicator":"#9CBEFF"}}}
      }
    },
    "app-icons": {"style":{"shape":"pixel","size":64}}
  }
}
```

```sh
scenepack build 岛屿 岛屿.scenepack
scenepack check 岛屿.scenepack
scenepack plan 岛屿.scenepack --only desktop
```

没有安装命令行时，从 Skill 目录以 `python3 scripts/scene.py` 替代 `scenepack`。用 `unpack` 拆开已有 v4 或 v5 包能得到原底包和素材。用 `build` 重新生成校验清单。

**四张独立背景**可以在 `desktop.variants` 中给四个时段各写一份 `{"assets":{"background":"assets/day.png"}}`，分别改成对应的文件名。相同时段可以直接共用同一路径。外层只接受登记过的静态 PNG，单张不超过 8 MiB，总共不超过 32 MiB、64 张。长视频只放在底包里。Mac 的桌面设为自动时按主题的本地时刻表换图。手动固定日间或夜间时，优先听从本机编辑。

## 让人认得出应用

从 Mac 1.8.4 起，在底包的 `bars.json` 里设 `"appIcons": "system"`，可以让图鉴、轮盘、场景右栏和景匣 Dock 都显示 Mac 应用原图标。名片和场景的插画、按钮和运行提示仍随主题变化。切回 `"theme"` 会恢复作者提供的图案。见[上下栏图案](artwork.md#横幅怎么铺满)。

在 v4 主题里，`launcher` 的 `style` 同时设 `"layout": "grid"`、`"font": "serif"`，应用和启动器都不用像素形状或自带的 `frame`，就会得到八列五行的背包。左边选应用，右边看详情。点图标立即打开，按方向键只切换选中项。Tab 打开八方向轮盘，场景保持可见。M 打开地图，右边能访问被宽屏裁掉的物件。带自定义布局的 v5 主题按作者自己的界面显示。

## 给主菜单换一张近景

先在底包的 `desktop/scene.json` 里给人物或物件加一个 `hotspots` 条目，例如 `{"action":"menu","rect":[0.37,0.42,0.07,0.21]}`。坐标只作示例，制作方法见[可交互桌面](visual.md#制作可交互桌面)。主菜单也能用 Esc 或 B 打开。热点的动作只负责开菜单。

想让菜单展开时看见向导的正面，在 v4 的 `components` 中使用下面的 `launcher` 配置。把三张 PNG 放进外层 `assets` 目录。左侧约三分之一会被菜单遮住，重要人物放在画面右侧。圆形头像用方图，脸放在中央。没有近景时沿用桌面。

```json
{
  "launcher": {
    "style": {"layout":"grid","shape":"rounded","font":"serif","spacing":12},
    "assets": {"icon":"assets/portrait.png","background":"assets/near-day.png"},
    "variants": {
      "dusk":{"assets":{"background":"assets/near-night.png"}},
      "night":{"assets":{"background":"assets/near-night.png"}}
    }
  }
}
```

清晨和白天会用日景。黄昏和夜晚共用同一张夜景，也能给四个时段分别配图。菜单头像使用启动器图标。图鉴在衬线体网格下每页可放 8 列、5 行。主题自带物品边框、像素样式或 v5 布局时优先用作者的设计。

外层静态 PNG 可以保留像素数据之前的单个 C2PA `caBX` 来源记录，最大 128 KiB。景匣只检查封装、长度和图片结构，不跟随链接或验证签名。来源记录不能替代使用许可。

## 看懂兼容结果

点「主题兼容情况」或「查看必需项」或看 `plan` 返回的 `roles`。`native` 表示完整支持该声明，`partial` 表示用到其中一部分，`preserved` 表示留在原包里。`blocked` 为真时，作者要求的效果无法完整实现。可以收藏或预览，不可直接启用。不要自动删除必需项或拆掉外层来绕过检查。

`world 文件.scenepack 空目录` 只读出图鉴所需的桌面和图案，返回 `digest`、`available`（包内组件）和 `components`（快速切换的组件）。用户明确要切桌面时，可以运行 `use-world 文件.scenepack --expect 摘要`。应用前内容有变就会停下。`share` 的完整、短片和无视频模式保留 v4 或 v5 外层。仅配色模式只导出色板。`arrival` 和 `inventory` 是安装后命令行的本机操作，主题包不能自行调用。

## 让作者自己排版

如果你只想换背景、徽记和物品格，前面的 v4 示例就够了。想把工具栏放在右边、把背包换成可搜索的列表，才需要 v5。景匣 1.10.0 会在图鉴中打开这套布局。它认识行、列、按钮、标签、图片、空白、搜索框和本机应用列表。按 Esc 清空搜索、收起主题窗口，最后回到标准图鉴。顶部的「应用图鉴」和关闭按钮始终由景匣提供。

下面是一份完整的 `manifest.json`。放在新目录中，旁边放一份带桌面的 v1 到 v3 包，取名 `base.scenepack`。选择 `required: false` 表示作者允许在不能接管系统边栏的平台上只启用兼容部分。只在你自己的新包里做这个选择。

```json
{
  "format":"scene.pack/5",
  "id":"harbor-library",
  "name":"港口藏书室",
  "version":"1.0.0",
  "base":"base.scenepack",
  "components":{"launcher":{"style":{"shape":"rounded","spacing":12}}},
  "ui":{
    "format":"scene.layout/1",
    "required":false,
    "entry":"library",
    "surfaces":{
      "shelf":{
        "presentation":"edge","edge":"right","width":184,"height":600,
        "title":"侧栏",
        "root":{"type":"column","gap":12,"padding":16,"children":[
          {"type":"label","bind":"world.name","role":"title"},
          {"type":"label","bind":"clock.local"},
          {"type":"button","label":"找应用","action":{"id":"open","surface":"library"}},
          {"type":"spacer","expand":true},
          {"type":"button","label":"黄昏","action":{"id":"preview_phase","phase":"dusk"}},
          {"type":"button","label":"自动","action":{"id":"follow_clock"}}
        ]}
      },
      "library":{
        "presentation":"window","width":650,"height":480,"title":"应用",
        "root":{"type":"column","gap":10,"padding":18,"children":[
          {"type":"label","text":"藏书室","role":"title"},
          {"type":"search","label":"按名字找应用"},
          {"type":"collection","label":"本机应用","source":"apps.installed","arrangement":"list","expand":true},
          {"type":"button","label":"收起","action":{"id":"close"}}
        ]}
      }
    }
  }
}
```

用 `scenepack build 藏书室 藏书室.scenepack` 打包。把包拖到图鉴。底包有 `apps/palette.json` 时，预览会跟随作者的日夜配色，不会自动更改其他软件。要改成四列格子，在 `collection` 中把 `"arrangement":"list"` 改为 `"arrangement":"grid","columns":4`。要换成底栏，把 `shelf` 的方向改为 `bottom`，宽高改为 920 和 88，根节点从 `column` 改为 `row`。

每份布局正好有一条边栏和一至三个窗口，总计最多 128 个节点，最多嵌套 12 层。只读本地数据。不能提供程序路径、命令、网址、脚本或自动执行的动作。应用名和启动目标由本机确定。工作区按钮在 Mac 上会置灰。边栏只在图鉴内可见。布局标为必需或省略 `required` 时，Mac 允许交互预览和收藏，不应用到桌面。不要通过改包、退回底包或自动移除字段来绕过这个限制。
