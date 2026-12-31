---
name: scene-pack
description: "为 macOS 和 Linux 景匣创作、导入、切换和恢复 .scenepack 主题，包括游戏风应用图鉴、Linux v4 主题、v5 布局预览和四时段外观。用户提到景匣、ScenePack、主题包、用作品或图片定制桌面和 Dock、访达文件图标、应用配色、锁屏和解锁视频，或要求给旧包加内容、减小体积、做可分享的主题时使用。"
---

# 景匣 ScenePack

先确定交付物。用户要文件，就交一份已读回检查的包和预览。用户要在本机启用，再做应用前检查。用户要关掉效果，优先用「恢复原貌」。前面说过的偏好直接沿用。 **创作可以使用 AI；导入不依赖 AI。** 主题携带受校验数据，只有可信适配器负责执行。

## 先看画面，再决定做哪些组件

- 先看能用的原图和视频。只有作品名时按[静态主视觉](references/casting.md)确认辨识度。选出画面里两三个具体物件，给每个需要设计的部位找到对应物。例如石桥的拱线可以变成桌面上沿的淡纹，提灯可以变成 Mac 菜单栏里的景匣徽记。保留原生菜单，别画第二排菜单或按钮。换到海港电台，就从灯塔、调谐盘和波形出发。看不出主题区别时，重新设计轮廓和材质。
- 整套主题优先做好日夜画面、通用色板和用户点名的部分。按[画面和热点](references/visual.md)与[上下栏图案](references/artwork.md)绘制可替换的透明图层。菜单栏、Dock、访达和终端分别检查文字与原生控件。图标缩到实际大小再看一遍，避免所有软件只剩同一个徽章。
- 用户未指定软件，且希望覆盖常用应用时，只问一次「通用外观之外，哪些软件值得单独做？比如 VS Code、Codex 或聊天软件。」继续做通用部分。已有选择或只改一个组件时跳过。先用一份日夜色板映射到多款应用，再为指定对象定制。[应用适配](references/applications.md)区分应用内部配色、窗口描边和 Dock 图标。
- 只加要求的组件。缺项就保留现状。一个图标、一张背景、一组文件标签或一段解锁视频都能独立成包。制作时不要套用上次作品的全部素材，应用时不要默认选择「切换整套」。
- 对锁屏、登录和开门的要求，读[两段视频与验证](references/login.md)。锁屏循环一段，解锁后播另一段。登录后可以复用解锁片段。只有背景时如实说明。保留用户计时、验证和隐私设置。

## 做一套能用的游戏风桌面

读[应用图鉴和四时段主题](references/worlds.md)。先拿现有桌面包试图鉴。让徽记、物品格、常用软件图标和快捷栏用同一套图案，确认文字在白天和夜晚都能看清。用户需要自定义图鉴形状、字体风格或清晨、白天、黄昏、夜晚四个时段时，再给底包加 v4 外层。要让作者控制侧栏位置、网格列数或搜索列表，再考虑 v5 的 `ui`。Mac 在图鉴内预览布局，不会替换系统栏或切换 Linux 工作区。检查 `plan` 的 `roles`，报告未支持的必需项。保留原包和未启用的组件，不要把图标外观说成已改应用内部。

做应用密集的主题，先让人认得出应用。Mac 1.8.4 的 `bars.json` 可设 `"appIcons": "system"`。画控件、明暗和布局，保留用户熟悉的应用图标。要用作者画的替图时设 `"theme"`。做完按 B 查看应用，试四种排序，确认换主题再回来仍记得选择。排序和轮盘位置留在本机。

实测上沿时，分别打开场景、主菜单和图鉴，至少等两秒再看。挑屋顶或树枝这类跨过菜单栏的物件，检查图案有没有断开。再点开应用，确认景匣退到桌面层，Mac 菜单仍能点。别为修接缝换掉用户的锁屏视频。

参考游戏时，按场景、菜单、背包、轮盘、地图分别找同平台的实机图。对照两种以上物品和不同光线，分清正常操作、悬停与编辑。剔除带手柄提示、手机触控、裁切或拼接的图，再量边距和列数。用自己有权使用的素材，别把参考截图放进分享包。

做一个能点的向导时，在最终底图上量出 `menu` 热点。场景中按 Esc 打开主菜单，按 B 直接看全部应用。要换近景和名片头像，用 v4 的 `launcher`。按时段逐张点人物测试，检查菜单不要盖住右侧主角。按 Tab 点第八格添加一个应用，确认第七格仍可以留空，选择不会启动应用。

打开「主题组件」对照 `world` 返回的 `available` 和 `components`。前者是包内项目，后者只含快速切换的桌面和可选主题栏。需要访达、终端、其他软件或视频时，点「选择组件」。复用本机已保存的选择要先核对本次会更改和收起哪些效果。文件或文件夹的授权每次单独取得。

做沉浸式演示时，先在主题名菜单选「这套主题先进入场景」。试一次从场景打开应用、收起最后一个窗口、回到场景。再确认切去其他应用时不会被打断。物件平时不显示标记，移入或用方向键选中再提示。按主题检查右侧常用栏能否收起和返回。底部 Dock 的双向同步会改系统固定项，只有用户明确要求时才开启。图鉴快捷栏、首屏、自动返回、登录和解锁后是否展开都属于本机设置。不要把本机路径、应用清单或登录偏好塞进主题包。

## 离线创作器

无现成素材可先用 [离线世界创作器](references/world-creation.md) 生成原创四时相画面、图标、Dock、Finder、终端、Chrome 和通用色板。运行 `python3 scripts/create_world.py list`，或 `python3 scripts/create_world.py create 海岸来信 --style garden --name '海岸来信'`。加 `--v4` 生成扩展包并保留 v3；先 check 和原生预览。保留实机图、艺术联系表、原生导入状态三者的区别。无需为统一观感注入代码；没有公开适配接口的应用保留原貌。

## 制作和检查

从 Skill 所在目录运行以下命令。需要 Python 3.9 以上。装过命令行工具也可用 `~/.local/bin/scenepack` 代替 `python3 scripts/scene.py`。景匣 1.8.5 能打开 v1 至 v5，完整布局支持范围见 `references/worlds.md`。输出到新文件，保留原件。

**从文件夹制作**时按[素材清单](references/guide.md)命名。已有素材就从 `make` 开始。新建目录可用 `init`，它提供一份会打包的色板和三份需改名才会生效的示例。无需应用配色时移走 `palette.json`。只放一张 `bar-home.png` 或 `icon-pdf.png` 就能单独做桌面按钮或 PDF 图标。按 `included` 和 `notes` 核对已打包和遗漏的素材。

```sh
python3 scripts/scene.py init 海岸来信 --accent '#318E9C'
python3 scripts/scene.py make 海岸来信 海岸来信.scenepack
python3 scripts/scene.py check 海岸来信.scenepack
python3 scripts/scene.py plan 海岸来信.scenepack --thumbs 预览
```

**需要逐个指定文件**时用 `create`，按需加 `--desktop`、`--bars`、`--items`、`--finder`、`--finder-dark`、`--chrome`、`--terminal`、`--apps`、`--lock`、`--entry`。桌面源是已校验的 `.blockskin`。要从图片生成交互桌面和配色，用 `design` 加 `--art day.png --zones zones.json`，可加 `--night`。取色可用 `palette --image day.png --out colors.json`。完整参数见[格式和兼容性](references/format.md)。

**给已有主题加图案或视频**时优先用 `share --mode full` 继承其余内容。换画面后复核日夜和各个部位。只请求添加应用色板时才用 `upgrade` 或显式传配色。示例命令按需要选用。

```sh
python3 scripts/scene.py share 原包.scenepack 新版.scenepack --mode full --bars 素材/bars.json
python3 scripts/scene.py share 新版.scenepack 分享.scenepack
python3 scripts/scene.py colors 分享.scenepack
```

默认另存约 15 秒锁屏原画短片，图片和解锁片段完整保留。用 `--mode full` 保留整段原片，`--mode lite` 去掉两段视频，`--mode colors` 只留配色。核对帧数、时长、首尾接缝和体积。不要为了缩小体积偷偷降分辨率、降帧、换画质或删组件。只发布有再分发权的内容，私有文件保留在本机。

## 在 Mac 上应用

- 看 `plan` 的组件清单。先核对范围、所需权限、版本和手动步骤。只收藏用 `library add`。启用时传入本次预览的摘要和明确选中的组件，参见[切换和关闭](references/applications.md#切换和关闭)。只改桌面上沿和 Dock 时可单选 `bars`，它会保存到当前景匣桌面。先检查当前桌面是否就是用户想改的那一套，传入这次计划给出的 `--bar-target`。结合已启动的 `scenepack status` 检查图案是否读出。
- 涉及真实文档时，按[文件图标与标签](references/items.md)只处理用户选的文件夹。预览文件明细和变更种类，沿用核对结果。换目录或文件发生变化时重新预览。不要把目录、授权、备份、命令或密码写进包里。
- 分别报告文件通过检查、预览结果、组件应用状态、用户还需确认的系统动作。能看到预览并不能证明已切换、已在浏览器启用或已锁屏播放。缺权限时让用户在系统窗口完成，保留能独立完成的工作。
- 需要恢复时先看 `off --dry-run` 和 `off` 的逐项结果。保留应用、主题、原素材和编辑。仅回退最近一次用 `history` 和 `undo`。只有用户明确要求卸载时才用 `uninstall`。

## 在 Linux 上应用

在包含生态适配器的源码根目录，运行 `./linux/scenepack ecosystem plan 包.scenepack` 核对组件、权限、必需项及确定性导入摘要；`./linux/scenepack ecosystem launch 包.scenepack 新会话目录` 启动独立原生体验。 `ecosystem prepare` 只生成文件；`ecosystem apply-apps` 只给明确选择的应用配置实施可回退事务。Mac 的登录、解锁、Dock 同步与 Linux 的原生 Shell 是不同能力，不把预览说成真实启用。参见[世界创作与 Linux 路径](references/world-creation.md)、[统一 Linux 指南](../../linux/README.md)。
