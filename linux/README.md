# 一包导入：生态会话实验

参见 [One pack, one world](ECOSYSTEM.md)，从普通 ScenePack 一次导入生成真实独立 Wayland 会话、原生热键栏、应用目录与跨应用主题。

# ScenePack for Linux · 景匣 Linux 预览版

本统一分支合并 macOS 1.10.3 与 1.11.0 正式版源码与此前所有 Linux 实验，保留既有 Linux 适配；新增按本地时钟驱动的四阶段原生场景、可选原生 Qt 工作室以及独立 Sway/Wayland 桌面原型。沿用现有主题包、校验与事务格式；Mac 原有运行逻辑与新 v5 布局、v6 游戏引擎均保留。Mac 专属控件不等于 Linux 已实现。

| 组件 | 现阶段支持 |
| --- | --- |
| 世界时钟与原生预览 | 本地时间/手动预览、四阶段共享角色色板；真实 Qt 渲染与跨相位渐变验证 |
| 独立 Wayland 桌面 | 以真实 Sway 运行独立嵌套会话、窗口边框、工作区、原生 panel 及菜单；GitHub Actions 真 Sway headless 通过；本地嵌套图形会话待验证 |
| 原生探索 | [场景、应用图鉴、8 位轮盘、地图与菜单](EXPLORER.md)；共用 Mac 的四时段图像、热点与 launcher 素材，支持新版麦灯谷八位物品栏 |
| 桌面 | GNOME 浅/深色静态墙纸、自动随系统设置或按包中的 `look` 固定昼夜、保留原配置并撤销 |
| Chrome | 原有三个本地组件导出，可在 Chrome 手动加载、检查与撤销导出 |
| 热点/昼夜 | 本地独立 HTML 预览，只模拟动作，不启动任何应用 |
| 色板工作室 | 本地抽取明暗色板、编辑、对比度校验、终端/编辑器与登录外观示意 |
| 通用应用适配 | 8 个内置适配方式（Kitty/Ghostty/Alacritty/VS Code/VSCodium/Cursor/Foot 两种格式）及本地未知应用声明式映射；计划、应用、验证、撤销 |
| 其他配件 | 导出 Konsole、KDE Color Scheme、Waybar、GTK3、Neovim 等原生颜色格式，不自动激活 |
| 原生图标主题 | 24 种原创标准语义图标，陌生应用可选显式桌面项 Icon 名进行类别映射，未选图标继承原主题 |
| Plasma 6 | 固定 QML 墙纸插件实验导出，原生实机尚未验证 |
| 登录画面 | 独立 Qt Quick 背景实验台；实际 SDDM Qt6 test mode 已离屏验证，不接触认证，不部署 SDDM |
| Finder、动态 Dock、真实锁屏 | 尚不支持，不修改对应 Linux 应用或系统配置 |

**唯一 Linux 开发入口：** `linux-unified-world`。旧实验分支的提交已成为此分支祖先，而非删除代码，v5 基准历史可从 [e9efb207](https://github.com/Phyll1s0/scene-pack/commit/e9efb20705d2f33cd43d52344042e46ad6488179) 查看。Mac 正式版和 Workbench 提交均完整保留；不修改 Mac 主分支。

[实景图集、完整测试证据与可导入原创新版主题](../docs/native-explorer/README.md)。
[互动桌面 Living Garden（种菜、钓鱼）](../examples/living-garden/README.md) · [v6 便携模块规范](../docs/skinpack-v6-play.md)。

## 1.11 对齐体验

- **同一包**：Mac Workbench 自带麦灯谷 v4 包无需重新导出。Linux 识别底部 + 像素外形 + 像素字体三项组合，使用原生八位物品栏、明确的第九格应用入口，`E/B/9` 打开图鉴、1–8 使用或分配本地槽位。其余旧主题保持原有侧栏。已验证 Mac `interface` 字段可安全保留；Mac 专属频道、仓库、调频进场控件仍明确回退。
- **同一世界**：对 v6（没有自定义 v5 布局）明确启用 `--play` 后，GTK 背景植物、钓鱼与应用图鉴、原生轮盘、地图和菜单同在一个 Sway 会话。底部 “Apps” 打开本机图鉴；点击/Enter 启动的应用使用工作区 2，而不是覆盖工作区 1 的世界。关闭最后一个新打开的窗口自动回来；任何时候 `Super+E` 回庭院，不结束仍在运行的应用。主动切换其他工作区会取消自动返回。
- **统一 Skill 创作**：Linux 使用 Pillow 本地从有界 PNG 取色，不依赖 Mac 或 AI；同一 `world.json` / `make` 路径可打包经校验的 v6 `play`，禁止主题注入脚本。
- **图形导入器**：选包、选择时段、看组件明细并明确勾选本地互动，再点击 Launch World；无须让 AI 执行任何应用。私有目录和外层系统配置仍分开。GUI 创建临时会话，关闭后临时游戏进度清除；要跨会话保存使用 CLI 明确的私有保存目录。

```sh
./linux/scenepack import examples/lantern-valley/Lantern-Valley.scenepack --plan
./linux/scenepack import examples/lantern-valley/Lantern-Valley.scenepack
python3 -B examples/jadewater/build.py /tmp/jadewater.scenepack
mkdir -m 700 ~/jadewater-saves
./linux/scenepack import /tmp/jadewater.scenepack --play --play-save-dir ~/jadewater-saves
```

Sway 自定义物品栏、游戏机制和应用入口都是引擎内受信代码；下载包的数据不会执行任意程序。除已声明的原生会话范围外，不会部署主机认证、系统登录、真锁屏或 bootloader。使用真实已知应用的标准配置接口时仍逐项预检，并按原有事务批准、回退。

## 快速开始

需要 Linux、Bash、Python 3.9+。GNOME 墙纸需要 GNOME 42+、GSettings schema、系统 Python 的 PyGObject（Debian/Ubuntu 为 `python3-gi`）及当前用户登录的 GNOME 桌面会话。没有 GNOME 时仍可打包、检查、预览、导出 Chrome。请勿使用 sudo 运行景匣。

从本分支源码运行，无需编译：

```sh
git clone --branch linux-unified-world --single-branch https://github.com/Phyll1s0/scene-pack.git
cd scene-pack
./linux/scenepack --help
./linux/scenepack demo Tidal-Radio.scenepack
./linux/scenepack preview Tidal-Radio.scenepack Tidal-Radio.html
./linux/scenepack plan Tidal-Radio.scenepack
```

双击新生成的 HTML，点灯塔、房屋等热点，或切换日夜。真正应用墙纸，仅执行自己选择的操作：

```sh
./linux/scenepack apply Tidal-Radio.scenepack --only desktop
./linux/scenepack apply Tidal-Radio.scenepack --only chrome
```

Chrome 导入返回导出目录。在 `chrome://extensions/` 打开开发者模式，按需加载其中的 `theme`、`newtab`、`google-site`（后者是可选网站外观，请核对权限）。景匣不会自行访问或修改浏览器个人资料。

可选：`bash install.sh --dry-run` 检查安装位置，`bash install.sh` 安装指向当前源码目录的 `~/.local/bin/scenepack` 链接。如果同名工具已存在则拒绝覆盖。安装后保留源码目录；链接被移除不影响已导入主题。Linux 版暂不安装 Mac app 或创作 Skill。

## 独立桌面世界 · Blockwild

![实际 Qt 原生工作室渲染截图，黎明、白天、黄昏和夜间](../tests/fixtures/Blockwild-Clock-Contact-Sheet.jpg)

[World Session 使用、架构及验证边界](WORLD_SESSION.md)；先用 `./linux/scenepack world prepare /tmp/blockwild-assets` 生成四阶段素材，再用可选原生 Qt 预览检查。独立 Sway 会话不替换现在的桌面。[真实 native headless 测试已通过](https://github.com/Phyll1s0/scene-pack/actions/runs/52785329941)，CI 提供 compositor 截图 artifact；本页四时相拼图来自实际 Qt 预览。

## 通用应用适配工作流
下载 [潮汐电台控制中心](../tests/fixtures/Tidal-Radio-Control-Center.html)（raw 文件），浏览器可直接试用完整交互流程与隔离测试记录。原始的八个示例配置实际执行了明暗配色、恢复与冲突保护；页面自身只模拟操作。

![Debian Chromium 中实际渲染的景匣控制中心截图](../tests/fixtures/Tidal-Radio-Control-Center.jpg)

```sh
./linux/scenepack apps discover
./linux/scenepack apps registry
./linux/scenepack apps plan Tidal-Radio.scenepack --look dark --only kitty vscode
./linux/scenepack apps bundle Tidal-Radio.scenepack radio-bundle
```

每个应用按明确的公开配置接口映射语义色板；陌生应用通过明确选择的真实配置、已有颜色字段和文档生成 `scene.adapter/1` JSON，不需要写插件程序。检测、预检、真实运行分开报告；不声称所有应用、私有 UI 自动兼容。检查、应用、撤销、开发与贡献见 **[通用应用适配器指南](APP_ADAPTERS.md)**。不要对尚未确认的实际配置执行 apply。

还可以试用 [原生图标主题预览](../tests/fixtures/Tidal-Radio-Icon-Preview.html)：不需要应用私有 UI 接口，使用 Freedesktop 原生主题规范。未知应用经只读识别其自己声明的、可安全映射的图标名和类别，明确选择后生成新主题；原品牌图标文件并未更改，不支持主题解析的应用保留原图标。

![Debian Chromium 实际渲染的统一原生图标预览](../tests/fixtures/Tidal-Radio-Icon-Preview.jpg)

## 配色工作室与实际 demo

直接下载 [Tidal-Radio-Studio.html](../tests/fixtures/Tidal-Radio-Studio.html)（GitHub 文件页面选择 Download raw file，再本地双击；无服务器、帐号或网络依赖）。包含潮汐电台原创素材、切换昼夜、局部热点、配色编辑、实时终端/编辑器示意、环境动效和登录背景示意。最后一项不采集密码、不是实际登录界面。动效默认关闭；页面隐藏或浏览器减少动效时停止。

提取与原生导出需要系统 Python 的 Pillow（Debian/Ubuntu 常见包名为 python3-pil）；既有命令不需要 Pillow。

```sh
./linux/scenepack capabilities
./linux/scenepack palette Tidal-Radio.scenepack radio-colors.json
./linux/scenepack studio Tidal-Radio.scenepack radio-studio.html
./linux/scenepack studio demo/art/day.png day-studio.html
# 分享用紧凑 HTML，不改变原包或原图
./linux/scenepack studio Tidal-Radio.scenepack compact-studio.html --compact
```

抽取缩采样至最多 128×128 像素，忽略近透明像素，按面积加权进行感知空间聚类，自动为白天/夜晚生成五种 palette 角色，并将文字、点缀、提示色对背景和面板调整至 WCAG 4.5:1。提取是本地确定性算法，不依赖 AI 服务；未做 ICC 色彩管理。手动编辑的低对比度草稿允许保存，但不能导出直到对比度通过。

点击下载双配色 JSON，再应用到新包或导出 app 色板：

```sh
./linux/scenepack studio Tidal-Radio.scenepack revised.html --palette scenepack-palette.json
./linux/scenepack recolor Tidal-Radio.scenepack Tidal-Radio-midnight.scenepack --palette scenepack-palette.json --look dark --id tidal-radio-midnight
./linux/scenepack export-apps scenepack-palette.json app-themes
```

原 v1 包只容许一套 palette，recolor 把选定明暗模式同步到桌面、终端配色、Chrome，并用原校验器重算摘要；不会覆盖原包、图片、热点或动效参数。新目录中是 Kitty 明暗配置（含 16 ANSI 色）、VS Code 纯数据主题 extension 源码与说明。手动 include Kitty 文件或在 Extension Development Host 试用 VS Code 主题（没有运行时代码或自动安装）；不改真实全局配置。选择原主题/移除 include 即可恢复。现有 Chrome 组件可从 recolor 后的包继续生成。

## Plasma 6 / 登录背景实验

```sh
./linux/scenepack export-plasma Tidal-Radio.scenepack native-radio
```

生成的是可检查的固定模板和通过校验的独立本地包，**不是安装操作**：

- native-radio/plasma/：KPackageStructure=Plasma/Wallpaper，WallpaperItem QML 原生入口；按 1.3 桌面日夜图、受限动画参数和热点生成。支持按本地时钟四阶段（motion opt-in 时 650 ms 渐变）、手动昼夜与静态回退、默认关闭、5/12/20Hz 可选的轻量星光/气泡/混合粒子、glow 与仅热点局部 ripple、可选择的局部热区。只有 light 模拟真实切换昼夜，其他热点以提示模拟，无应用启动能力。
- native-radio/greeter-background/ui/Preview.qml：独立 Qt Quick 窗口，用于查看动画背景和昼夜效果；GreeterBackground.qml 是背景组件而非 SDDM login theme。没有入口凭据 UI、认证动作、SDDM metadata、管理员安装或登录管理器配置。
- native-radio/SHA256.json：导出文件摘要，用于复查。

建议在可回滚的 Plasma 6 Wayland 虚拟机中，先审阅导出目录 README 和 metadata。确认未安装同 ID 插件后，可**由用户**使用该环境自带的 kpackagetool6 --type Plasma/Wallpaper --install <导出目录>/plasma，然后在原生 Desktop & Wallpaper 设置里选择它。默认静态；主动开启 Motion 或 Hotspots 前先试用。恢复时先选回旧壁纸，再按 README 给出的精确 ID 移除插件。不会自动替换既有 wallpaper 或 panel 配置。实验台使用实际环境的 Qt 6 QML runner，先核对 --help。

**实测与限制**：已在隔离的 Qt 6.8.3 / PySide6 软件后端 offscreen 渲染共享 Qt Quick 场景和登录背景实验台，验证了 960×600 日夜真实帧、动效启停、隐藏停止与独立桌面窗口的热点点击/空白点无动作，修复了 QML delegate 作用域和切图瞬间销毁造成的两个 bug。见 [实际 Qt Quick 帧截图](../tests/fixtures/Tidal-Radio-Login-Lab.jpg)。进一步用实际 Debian SDDM 0.21 Qt6 greeter 的 `--test-mode` 在隔离临时目录验证共享 QML 图像加载与动画。可用 `./linux/scenepack apps sddm-lab Tidal-Radio.scenepack`（需已安装、独立核验 greeter 二进制）。云机没有真实运行 Plasma 6 桌面或生产 SDDM 会话，所以实际桌面宿主、桌面图标输入、多屏与真实登录仍须在可回滚 VM 中验证。真实 SDDM 登录、锁屏、PAM、权限配置均未修改，也不提供 root 安装命令。下一阶段原生 renderer/部署与权限边界详细见 [Linux 系统级架构与实施路线](ARCHITECTURE.md)。

## 恢复设置

如果已经在 Chrome 中加载过景匣组件，请先手动移除扩展或恢复原主题，再撤销本地导出。

```sh
./linux/scenepack history
./linux/scenepack undo <事务编号>
./linux/scenepack restore --dry-run
./linux/scenepack restore --yes
bash install.sh --remove --dry-run
bash install.sh --remove
```

GNOME 版使用当前用户 GSettings（`picture-uri`、`picture-uri-dark`、`picture-options`），恢复时还原原来的用户值（若最初未设置，则重置为系统默认），不更改系统浅色/深色开关。未完成导入会尝试回滚；发现用户之后手动改动的墙纸或 Chrome 文件会停止恢复并保留记录。

本地事务记录和内容校验缓存位于 `${XDG_STATE_HOME:-~/.local/state}/scenepack/`，设置引用的图片需要持续存在，因此恢复不会强制删除缓存。请先恢复所有主题、手动移除 Chrome 扩展，再自行处理不再引用的缓存及源码目录。该目录不会写入或上传到主题包。Linux 版没有使用任何 Mac 系统路径、管理员授权、登录项或自动启动。

## 测试

```sh
/usr/bin/python3 -I -B -m unittest discover -s tests -p 'test_linux*.py'
node tests/linux_studio.cjs
python3 -I -B -m unittest discover -s tests -p 'scene_*.py'
```

Linux 测试覆盖真实 CLI 的示例包、预览、无桌面时的拒绝、Chrome 导出/核验/撤销、安装链接冲突，以及 Gio 的内存 GSettings 后端中的应用、重复导入、恢复默认值、手动改动及失败回滚、固定昼夜。不依赖真实用户桌面或修改其他账户；实际 GNOME Shell 的视觉效果与持久 dconf 会话仍需实机验证。

工作室测试另覆盖图像采样、可读配色、色板改包与素材不变、应用配置导出、新目录冲突、Plasma 元数据/固定 QML/摘要、greeter 无安装入口与 HTML 转义。Node 使用合成 DOM 执行实际 demo 的事件处理（模式、编辑、重置、色条、登录示意、动效暂停和下载），不是浏览器渲染测试。

可选实际 Qt Quick 渲染回归（在隔离的 PySide6-Essentials 6.8.3 runtime 实测通过）：生成 native-radio/ 后，运行 python3 -B tests/qt_scene_preview.py native-radio（可加 --screenshot 指定新 JPEG 路径）。这个测试使用 offscreen，不启动真实登录管理器。

## 可选真实运行时测试

使用已安装、独立核验的程序，测试会分配临时 HOME 和应用目录。

```sh
/usr/bin/python3 -B tests/app_native_runtime.py Tidal-Radio.scenepack --kitty /path/to/kitty --foot /path/to/foot --nvim /path/to/nvim --gtk3
```

已实测 Kitty 0.51.1 与 Foot 1.21 旧版配置的两种配色（导出与受管配置），Neovim 0.13.0 读取 Normal highlight 的背景/前景，GTK3 读取两种配色的 Waybar 和应用样式。现代 Foot 可在确认支持双配置段的版本上增加 `--foot-dual`。

### Illustrated interactive world

See [Jadewater Valley](../examples/jadewater/README.md) for the four-phase
ImageGen artwork, anchored native planting/fishing, actual crop growth
sprites and the scene-backed application collection, wheel, map and menu.
The ordinary app palette/legacy adapters remain separate from native world UI.
