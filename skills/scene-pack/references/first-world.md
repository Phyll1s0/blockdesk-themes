# 从空目录到可以点的场景

使用本分支的 Skill。Mac 合成预览依赖 macOS 14 及以上和 Xcode 命令行工具，无需先安装景匣。命令从完整 Skill 的目录运行。仓库里的 `skills/scene-pack` 直接使用同一仓库的 `pack`，单独分发时用构建生成的 `scene-pack.zip`。

## 挑一种起点

| 手里的东西 | 入口 | 下一步 |
| --- | --- | --- |
| 想先看一个完整例子 | `python3 scripts/scene.py init 松林 --world` | 直接 `make` 跑通一次，再替换素材 |
| 想从干净的四时段画面开始 | `python3 scripts/scene.py init 松林 --world --minimal` | 只有四张底图、`zones.json`、`world.json` 和保留原图标的 `bars.json`。无应用色板和装饰图 |
| 已有一张图片或一组素材 | 新建空文件夹，按[素材清单](guide.md#素材清单)命名 | 只放请求的项目，日景用 `day.png` |
| 已有 v4 或 v5 包 | `python3 scripts/scene.py unpack 原包.scenepack 编辑目录` | 保留 `base.scenepack`，修改 `manifest.json` 和 `assets/` 后用 `build` |

```sh
python3 scripts/scene.py make 松林 松林.scenepack --id pine-house --name 松林
python3 scripts/scene.py check 松林.scenepack
python3 scripts/scene.py inspect 松林.scenepack
python3 scripts/scene.py preview 松林.scenepack 预览 --trial
```

把作者素材、包和预览放在同一级，下一次给包和预览换个新名字。`make` 输出 `included` 和 `notes`。看到遗漏先查拼写、引用和实际文件，未识别文件不会入包。

只换一处时，保留一个已检查过的旧包。用 `python3 scripts/scene.py inspect 松林新版.scenepack --against 松林.scenepack` 对比。看 `comparison.base` 的组件和素材、`world` 的分时图与界面角色、`settings` 的起始页、时段表和专用布局。每组都列出新增、缺少、相同、改变的项。即使图名相同，换了图的内容也能查到。主题包里少一段视频不代表这台 Mac 删除了视频。

## 怎样把样例换成自己的

样例用小图方便试跑。制作自己的主题时直接用高分辨率原图。完整样例还带 `palette.json`，它会让成品多一个应用配色组件。隐藏文件和以 `.example.json` 结尾的示例不会入包。

| 修改位置 | 会发生什么 |
| --- | --- |
| `day.png`、`night.png` | 底包提供日夜画面。先统一机位和长宽比，桌面用横向 PNG |
| `dawn.png`、`dusk.png` | 清晨和黄昏。开始时间在 `world.json` 的 `phases`，按本地时间依次递增 |
| `zones.json` | 物件动作和位置。矩形从左上角起算，四个数依次为左、上、宽、高各占原图的比例。换图后重新量，勿沿用小屋的点击位置 |
| `map.png`、`lamp.png` | 地图和徽记。换名字时同步更新引用。不同界面使用的图片可不同 |
| `bars.json`、`bar-*.png` | 上沿、Dock 和按钮。删掉不需要的图层，保留 `appIcons` 为 `system` 可用原应用图标 |
| `palette.json`、`appearance.json` | 日夜色板和桌面效果。无需软件配色时移走色板，桌面颜色改由图片推导 |
| `world.json` | 创作目录里的外层设置。只放 `format`、`phases`、`setup`、`components`、可选的 `interface` 和 v5 的 `ui`。内容仍须通过对应格式验证 |

`make` 自动生成底包和校验清单。比如 `world.json` 引用 `assets/dawn.png`，源图就放在 `day.png` 旁边，打包时会放入 `assets/`。完整展开的包用另一条 `unpack` → `build` 路径，素材才实际放在 `assets/` 下。

只需要日夜时可以删除 `world.json` 和它独用的图，底包仍可单独制作。需要将找不到的画面留给当前桌面时，直接制作不带桌面的组件包。不要加空白壁纸。

灯和地图是独立图层。换掉 `launcher.assets.icon` 和 `map` 引用，或者连同文件一起去掉。主页用 `bar-home.png`。保留原应用图标时，显式的 `bar-grid.png` 优先作为图鉴入口，缺少时才复用启动器图案。并排的按钮用不同轮廓。用 `inspect` 看 `dockButtons` 中每个时段实际选的图，留意 `identical`。这里只检查完全相同的文件，近似的图还要看合成结果。

想要静止画面时把 `appearance.json` 的 `enabled` 设为 `false`。重新启用会用到保存的数值，`tuning.density` 仍在 0.25 到 2 之间，`tuning.speed` 在 0.5 到 2 之间。

## 校准可点物件

打开预览文件夹里的 `zones.html`，和同目录的 PNG 一起保留。它离线运行，不会写入原包或连接桌面。

1. **看位置**。方框是原图物件范围，虚线圆是这次渲染得到的按钮。坐标原点在左上。按钮通常落在可见区域水平中间、距上边约四分之一高度处，最多偏移 26 个画板单位。遇到其他控件会让位。宽屏和窄屏的裁切可能不同。
2. **改草稿**。选物件，拖动方框或右下角，也可编辑百分比。方向键每次移动原图的 0.1%，加 Shift 为 1%。点击「添加热点」后拖出范围并选择动作。每份包 1 到 16 个，宽高至少为原图的 1%，不能重叠。所有时段共用位置。修改后隐藏旧按钮，避免把旧落点当成新结果。
3. **导出复测**。把导出的 `zones.json` 放回已经备份的素材目录。用新名字重新 `make` 和 `preview`，切换各时段和两个额外的屏幕比例。查 `report.json` 的 `hiddenHotspots`，还要确认虚线圈和物件能对上。

自动检查可用 `views.json`。`viewport` 是出图宽高，`imageFrame` 是底图在预览中的左、上、宽、高，前两项在裁切时可以为负。`controls[].rect` 是原图比例，`bounds` 是预览中的按钮像素范围。不要直接把按钮坐标写回源文件。

## 选界面

先按主题选择适合的操作方式。样例是一个起点。改成航站楼、书房或画室时，清掉原有灯、方格和工具栏，比较新画面缩小后是否仍能认出来。

- **像素物品栏**。在 `components.launcher.style` 组合使用 `{"layout":"bottom","shape":"pixel","font":"pixel"}`，不同时设置 `interface` 或 v5 的 `ui`。本分支的 Mac 显示底部八个快捷位和一个背包入口，Esc 居中菜单，E 或 B 打开九列三排背包。1.10.3 仍会打开同一份 v4 包，使用常规网格和菜单。
- **图册**。用 `layout: grid` 和 `font: serif`，不用像素外形和自定义应用格边框。适合风景加名片。用 `launcher.variants` 给菜单提供分时近景，见[主菜单](worlds.md#给主菜单换一张近景)。
- **频道和仓库**。用 [interface](worlds.md#让菜单和背包一起换) 逐项选择。不要给另一款游戏强加频道进场。用自己的图案，保留识别得出的应用图标。

普通主题电脑上不会凭空多出一套游戏按键。物品栏第 1 到 8 格使用景匣本机快捷位，第 9 格打开背包。热点写入[允许的动作](visual.md#制作可交互桌面)，软件清单、快捷位、权限和真实文件路径留在用户电脑上。

## 出图和试点

- `inspect` 只读文件。看 `components`、`roles[].blocked`、`launcher.day.inventory` 和 `launcher.day.style`。各时段分开读。`mapped` 为已映射，`effective` 给出宿主值。`conditional` 要结合页面看图，`fallback` 为宿主接管。组件的 `partial` 表示支持其中一部分，不要一概算失败或成功。
- `preview` 在独立窗口后台渲染。先看 `day-scene.png`、`night-scene.png`、`day-menu.png`、`day-inventory.png`、`day-wheel.png` 和 `day-atlas.png`。再看 `wide-scene.png`、`compact-scene.png`、`compact-inventory.png` 的裁切与文字。`day-bars.png` 和 `night-bars.png` 用示例应用绘制上下栏和常用栏，不能代替实机测试。
- `views.json` 给出示例窗口里的可点击区域。`report.json` 的 `hiddenHotspots` 表示未能完整放下按钮的画面。即使为空，仍须检查点击位置是否压在正确的物件上。场景画面不加常驻标记。
- `day-rail.png` 是常用栏的放大图。看前台和后台的标识是否抢眼，应用图标能否辨认。
- `--trial` 另存 `ScenePack-Trial.zip`。解压后打开 Trial.app，点示例应用进入常用栏，按 ⌘R 可以直接试常用栏。按 Esc 返回。试用不启动真实应用。窗口仅作本机签名，无 Apple 公证。试用压缩包里含场景素材，分享前核对隐私和授权。
- `world 文件.scenepack 读回目录` 可以检查编译前的桌面数据，目录可新建或留空。正式 1.10.3 需先建空目录。`plan --thumbs` 会检查真实应用的安装情况并输出本机信息，只在需要准备本机启用时用，不把完整输出随包发布。
