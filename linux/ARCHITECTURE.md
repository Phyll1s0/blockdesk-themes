# 景匣 Linux：从主题应用走向桌面环境

**2026-12-31 增量：** 新的 `linux-world-session` 实验分支同步 macOS 1.7，加入真正独立的 Sway/Wayland 会话原型、四阶段本地时钟、原生 Qt 工作室和可复用 Plasma/QML 时钟模式。入口与组件协议见 [World Session](WORLD_SESSION.md)。原生 Qt 6.8.3 渲染已实际核验；Sway 1.10.1/wlroots 0.18.2 的 headless/pixman 后端启动到建立 Wayland socket 时被云机 AF_UNIX 策略拒绝，随后独立分支的 [GitHub Actions Debian trixie headless 原生 smoke](https://github.com/Phyll1s0/scene-pack/actions/runs/52785329941) 成功完成，真实输出、两原生 Foot 窗口、工作区切换、同 PID 相位更新、原生 bar 颜色读回及两张 compositor 截图验证通过；仍不等同于实体 Wayland/X11 嵌套会话、真实 Plasma 或生产登录验证。下面是原 linux-port 设计及其已完成、未完成边界。

**设计日期：2026-12-30。** 本分支真实交付：GNOME 42+ 静态日夜墙纸、Chrome 本地组件、双配色工作室、通用应用颜色适配器、10 种原生应用主题格式导出、Freedesktop 图标主题导出、固定的 Plasma 6 WallpaperItem 插件源码导出，以及不接收认证凭据的 Qt Quick 登录背景实验台。云机没有真实 GNOME/KDE/SDDM 会话；已在隔离 Qt 6.8.3 offscreen 软件渲染实际共享 QML 场景与登录背景实验台，实际 SDDM 0.21 Qt6 greeter 离屏 test-mode 加载/动画已验证；未验证真实桌面宿主/生产认证；以下锁屏、系统面板等仍是设计路线，不应误认为全部实现。

## 1. 选择系统层

Linux 确实比 macOS 开放，但大部分需求不是改内核，而是登录管理器、桌面 Shell、窗口合成器、工具包和应用各自的扩展面。直接改发行版源码会增加升级维护成本并可能破坏桌面或登录。优先公开的插件、主题、协议，有真实能力缺口才考虑上游贡献。

**首选实机：KDE Plasma 6 + Wayland，再配合 SDDM（仅目标机确实使用 SDDM）。** KDE 原生墙纸插件、面板、Widget、颜色方案、Plasma Style、KWin 扩展和 SDDM 主题可以保留真实任务栏、窗口和认证 UI，不仿造 Dock 或全屏截图。GNOME 保持基础兼容；Hyprland/Omarchy 是另一条桌面组合路线，不能把 Omarchy 文件结构硬套给所有 Linux。X11 最后兼容。

| 功能 | KDE Plasma 6 / Wayland | GNOME / Wayland | Hyprland / Omarchy | X11 |
| --- | --- | --- | --- | --- |
| 静态图/昼夜 | 原生 wallpaper；当前导出实验插件 | 当前 GSettings 适配，需实机验证 | hyprpaper 按版本适配，计划 | 桌面环境专用 API |
| 原生连续动效 | QML wallpaper 插件固定 renderer，已有实验导出 | Shell 扩展，受版本和稳定性限制，计划 | layer-shell 背景 surface，计划 | desktop window / compositing，实验 |
| 热点 | 当前实验插件局部可选热区，提灯切昼夜，其余动作仅示意 | Shell actor 受控交互，计划 | 仅 hotspot input region，禁键盘焦点，计划 | WM 提示，需先验证冲突 |
| Dock/panel | Plasma Style / 原生 panel/Plasmoid，逐项计划/恢复 | Shell 样式/明确用户安装的扩展 | Waybar 或原生 shell 配置 | WM/DE 配置各异 |
| 应用配色 | KDE 颜色方案 + 应用 adapter | GTK/应用公开主题 API + app adapter | Omarchy theme bundle + app adapter | app 配置同样各异 |
| 已登录锁屏 | KScreenLocker，优先原生背景 API | Shell unlock-dialog，不启用景匣扩展 | hyprlock 自有背景配置 | 已有锁屏器 |
| 未登录 greeter | SDDM 独立 QML，当前仅背景实验台/材料导出 | GDM 独立 profile；logo/banner 等有限公开设置 | 取决于实际登录管理器 | 取决于实际管理器 |
| 3D | 独立预览先验证，后由插件托管可信 scene | 暂缓重 3D | 独立渲染进程/layer-shell 可评估 | 暂缓 |

## 2. 真实桌面：不抢应用，不伪造窗口

### Plasma

KDE 的[原生主题与插件](https://develop.kde.org/docs/plasma/)分别定义 Wallpaper Plugin、Plasma Widget、Plasma Style、Color Scheme、Window Decoration、KWin Effect/Script 和 Login Screen。用户级 QML 壁纸插件由系统设置选择。Plasma Style 覆盖面板、Widget、OSD；颜色方案让遵守系统色的 Qt/KDE、部分 GTK（例如 Breeze GTK）应用共享配色，但不能强制所有 Electron/浏览器改变私有 UI。

[Plasma Desktop Scripting API](https://develop.kde.org/docs/plasma/scripting/api/)描述按 activity 与屏幕定位 Desktop containment、wallpaperPlugin、受管配置键以及 panel/Widget 的接口。先读取当前插件、containment 与值，再产生可逆计划，不直接改整份 plasma-org.kde.plasma.desktop-appletsrc。每个 activity/屏幕可能不同，默认只修改明确选择的输出，记录活动、containment、插件 ID、前后值及自己的资产摘要。实际 API/打包格式按被测试的 Plasma 6 版本使用，不盲用 Plasma 5 命令。

当前原型使用官方 KPackageStructure=Plasma/Wallpaper、KPlugin 元数据及 WallpaperItem（参考原生[元数据](https://github.com/KDE/plasma-workspace/blob/master/wallpapers/image/imagepackage/metadata.json)与[入口类型](https://github.com/KDE/plasma-workspace/blob/master/wallpapers/image/imagepackage/contents/ui/main.qml)，未复制其 GPL 实现）。导出器固定模板和验证后的 QML 常量数据，不接受包内 .qml/.js、shell 或 shader，图像缩至最多 2560×1440。静态默认、动效及热点 opt-in。渲染面和 hotspot 共用中心裁切映射；最多 8 粒子，50/83/200 ms 三档更新时钟，root/window 不可见/最小化时停止；**不能保证真实窗口遮挡、电池、锁屏事件已正确探测**，后续需要原生会话信号与资源实测。热点只允许 1.3 已有 action，light 可改变本地日夜，其他动作只显示提示；尚未接入真正的 app launcher。默认不抢点击，启用后的 desktop 图标/Widget 行为需实机测试。

下一步让已选择的固定 QML 插件由可回滚 adapter 管理，而不是编辑系统文件。Panel 交给原生 style 和逐项设置。KWin effect / Window Decoration 后做，不能因插件异常使窗口管理不可用。

### GNOME

[GJS 扩展结构](https://gjs.guide/extensions/overview/anatomy.html)显示扩展运行在 GNOME Shell 内，错误会影响桌面；Shell stylesheet 不会自动改变所有应用。 [session modes](https://gjs.guide/extensions/topics/session-modes.html) 和 [审核要求](https://gjs.guide/extensions/review-guidelines/review-guidelines.html) 表明普通扩展一般只在 user session 启用，锁屏模式需特殊理由；GNOME Shell 扩展还需遵守 GPL 兼容分发要求，不能假定 MIT 根仓库可直接复制 Shell 扩展代码。将来原生 renderer 若实现，单独审查许可证及 Shell 版本兼容，管理 signals/actor/定时器生命期。未验证版本只支持静态适配。不请求锁屏 mode、不重写系统资源文件；锁定、注销、退出、禁用时释放资源。

### Wayland / Hyprland

普通 Wayland 客户端不能任意枚举、全局定位或截获其他窗口输入。[wlr-layer-shell 协议原文](https://github.com/swaywm/wlr-protocols/blob/master/unstable/wlr-layer-shell-unstable-v1.xml)定义 background/bottom/top/overlay 层和键盘焦点、input region（该 XML 位于已归档协议仓库，实际须检查 compositor 宣告的版本）。只在 wl_registry 证实支持的 compositor 上创建背景 layer，不用 top/overlay 盖住应用，不请求 exclusive keyboard focus。默认空 input region，明确启用热点才为合法矩形设置有限区域，输出缩放/热插拔重新布局。不假设同一工具能在 GNOME、KWin、wlroots 通用。

Hyprland 原生 [hyprpaper](https://wiki.hypr.land/hypr-ecosystem/user/hyprpaper/) 支持本地图片和轮换，版本差异较大；先核查实际配置，固定 adapter 调用支持的接口。 [壁纸工具列表](https://wiki.hypr.land/0.56.0/useful-utilities/wallpapers/)有静态或动效 daemon，可考虑用户另选已有后端而不替换其配置。需要真正热区时再开发受控 layer-shell renderer。 [hyprlock](https://wiki.hypr.land/hypr-ecosystem/user/hyprlock/) 支持背景/时钟/登录输入等；景匣只考虑支持的背景外观，不把主题内命令传给 locker。Omarchy 只在确有该系统的机器上做主题管理器适配，其他系统仅可导出纯数据。

### X11

[EWMH 规范](https://specifications.freedesktop.org/wm/latest-single/)定义 desktop、dock、workarea 等窗口提示；[实施说明](https://specifications.freedesktop.org/wm/1.5/ar01s09.html)介绍 desktop 类型窗口。这是 WM 提示而非统一输入/合成保证，需确认不盖住原桌面图标/面板，不抢全局鼠标或键盘。不要用 Xwayland 窗口模拟整个 Wayland 桌面；X11 属单独兼容 adapter。

## 3. 动态登录壁纸：greeter ≠ lock screen

1. **登录后桌面**：当前用户的非安全显示层，可按明确选择替换墙纸。
2. **锁屏**：系统锁定同一用户会话，可能仍有私密窗口。由原生 locker 控制，普通背景进程只暂停、不负责锁定解锁。 [ext-session-lock-v1 协议](https://wayland.app/protocols/ext-session-lock-v1)隔离普通 surface，是特权锁定协议而不是动态壁纸 API；不拿它替代系统认证。
3. **未登录 greeter**：系统启动独立账户/进程。 [SDDM](https://github.com/sddm/sddm)使用 system user sddm，不是当前用户。 [GDM 登录指南](https://help.gnome.org/system-admin-guide/login.html)使用独立 dconf profile，[logo](https://help.gnome.org/system-admin-guide/login-logo.html)和 banner 等公开设置不等于能随意嵌入动效。 [GNOME Shell migration](https://gjs.guide/extensions/upgrading/gnome-shell-42.html)说明仅系统级扩展可使用 GDM mode。

**当前导出安全边界**：KDE+SDDM QML 背景是优先方向。已导出共享 SceneSurface 的 GreeterBackground.qml（不接收键盘、认证、真实账号，热点始终禁用）和独立 Qt Quick Preview.qml。只演示背景、昼夜、动效；无 Main.qml SDDM 入口、metadata.desktop 或系统安装器，不是可以被误选的生产 login theme。HTML 工作室另有完全离线的登录外观示意，故意不提供密码输入控件。

已实现独立 `apps sddm-lab`：临时生成无认证 Main.qml/metadata.desktop，只走真实 Qt6 greeter --test-mode 离屏，验证图像加载与动画前进。导出目录本身仍不能直接成为生产 SDDM 主题。下一步在独立 VM 的 stock SDDM 样本主题 test mode 中保留原生登录控件，测试兼容性。 [SDDM THEMING.md](https://github.com/sddm/sddm/blob/develop/docs/THEMING.md)描述 QtQuick 与测试， [KDE 登录说明](https://develop.kde.org/docs/plasma/#login-screen-sddm)提供测试模式示例。不同 Qt 版本/发行版命令名字和参数有差异，以实际 greeter binary --help 核实 test-mode；用户控制的测试不运行真实登录动作。背景从本机已验证资产加载，不接触系统用户 HOME、凭据、输入焦点和真实用户列表。

真实部署的准入条件：**用户另行明确授权、管理员亲自确认，且实际机器使用支持版本 SDDM**。资产必须放专用可供 greeter system user 读取目录，不暴露私密文件。只能安装维护者审核的固定 renderer，保留原生认证、会话选择、无障碍/电源控件，不替换发行版 stock theme 或共享系统 resource。不修改 PAM、polkit、自动登录、锁屏、磁盘解密或电源管理。先记原主题、确认 TTY/VM 快照恢复办法，并在 VM 测试主题失败仍可登录；另行设计最小权限、固定路径/摘要校验的安装器。**本分支没有 root 部署、登录管理器重启或生产认证变更命令。** GDM 原生动效暂不承诺。

## 4. 可维护架构

现有 scene.pack/1 严格拒绝额外字段；保持包语义，不在 1.3 清单塞任意脚本或安装路径。

- archive.py：白名单成员、格式/大小/散列与图像校验。
- palette.py / studio.html：本地双配色 draft、编辑、预览、重新打包及纯主题导出。scene.palette/1 不是新 pack 版本；recolor 只把明确选定一套写回合法 v1 包。
- native_export.py / native/：固定 renderer 生成器，导出声明式素材+可信 QML；Plasma/UI 与独立 greeter-background 实验台分开。下一阶段增设独立 renderer backend。
- app_registry.py / app_formats.py：版本化 `scene.adapter/1`、桌面项与配置候选只读发现、语义色板映射、公开主题接口。未知应用通过明确选择的现有 JSONC/TOML/INI 颜色字段声明映射，拒绝任意代码、任意文件。
- app_transactions.py：精确计划摘要、私有且耐久 journal、原子单文件写入/read-back、逆序恢复、受管字段冲突保护与保留独立手工改动。
- icon_theme.py：固定原创图标几何、Freedesktop 原生主题导出，显式本地图标名选择和继承回退；不读取现有品牌资源或修改启动项。
- app_exports.py：十种纯原生格式导出；app_dashboard.py：真实计划或隔离 fixture 的离线控制台；sddm_lab.py：独立无认证真实 greeter test mode。
- 独立 GNOME desktop 与 Chrome 适配仍使用原事务；Plasma 6 桌面和 Hyprland 实际安装/运行控制后续接入。
- 私有事务 journal + 内容地址缓存；未来为新 backend 增加 backend id、version、scope 记录，禁止跨环境混用。
- greeter 独立设计/export 权限层，不直接从用户会话部署。

**能力协商**：当前 capabilities 仅给会话/应用/实际配置管理器的提示，不连接 compositor，不保证其真实协议或版本。下一阶段后端应有 backend_id、版本范围、session type、capability、scope（preview/export/user/session-shell/administrator）、证据和拒绝原因；实际探测 Plasma D-Bus、GSettings schema/writability、Wayland registry、已安装 app 版本等。不能仅凭某命令存在断言原生功能可用，未知版本 fail closed。

**内容、互动和资源治理**：现有 palette 五色、热点动作、日夜图、appearance 映射到固定 renderer。未来的 3D/动效先定义有限的 v2 schema，不接收任意第三方 WebGL shader、QML、JS、URL、shell 命令或系统设置；只加载内置审核 scene type 和有限大小、格式、像素/网格数的授权资产。用户可按项禁止或绑定动作，真实应用入口只来自本地明确配置白名单，未授权则示意。渲染与 hit-test 共用坐标变换，非热点不拦截输入。整套系统不能收集全局按键/鼠标或密码、剪贴板，不自动联网，不提供 root 常驻进程。

资源目标需实际测量：正常可见 30fps 上限、低电量 15fps 或静态、锁屏/休眠/桌面隐藏停止，尊重减少动效。当前实验插件实际按质量档选择 200/83/50 ms 更新时钟（5/12/20Hz），默认关闭，未实现电池/真实遮挡判定；下一步接入桌面信号，若无可靠能力就采取保守 static fallback。多屏拔插、缩放、surface configure、锁屏信号需验证。限制 GPU texture/解码尺寸、动画数量、CPU/GPU budget；不宣称未经实测的功耗，renderer 崩溃时原系统墙纸可恢复。

**事务**：复用 engine.apply/undo，真实部署之前 plan 先列前后键/文件与权限，逐项确认后写入；持久化 journal、版本和受管内容摘要，读回验证，断电恢复逆序执行。若现值与计划后的值不匹配，保留用户改动并报告冲突。还原未设置键与原始值的语义差异；不删除未知数据。不同 backend/scope/user 的事务不混用，不因整个主题卸载而修改 greeter。

**应用**：Chrome 原有生成器、Kitty 双配色配置与 VS Code 纯主题 extension 已提供导出；需用户主动加载。当前已实现 Kitty/Ghostty 固定颜色区块、Alacritty TOML、VS Code/VSCodium/Cursor JSONC、Foot 双模式及旧版 INI，Konsole/KDE/GTK3/Waybar/Neovim 原生格式导出；见 [通用适配器](APP_ADAPTERS.md)。写入需版本/格式验证，尽量修改受管单行/include 或单个 JSON key，保留字体、shell、快捷键、API 配置和个人文件，不整体覆盖。背景无法通过公开 API实现则保留手动配置/示意，不注入 CDP 或补丁官方二进制。KDE Color Scheme/Omarchy bundle 经现有主题管理器导入，不盲用系统目录。

## 5. 顺序和验证矩阵

|阶段|交付|验收条件|
|---|---|---|
|P0 当前分支|GNOME 静态、Chrome、色板 Studio、Kitty/VS Code 导出、能力提示|独立 CLI；v1 校验；新文件不改原包或应用；对比度≥4.5；事务|
|P1 当前实验源码→实机|Plasma 6 WallpaperItem 插件，原生 desktop、局部热区、日夜/动效；共享 Qt Quick offscreen 已验证|在 VM Wayland 选择/卸载插件，验证多个输出/缩放/crop/点击穿透/Widget/图标，关闭后无工具残留，原墙纸恢复|
|P2 已实现可扩展 app adapter 与 KColorScheme 导出；真实面板后续|受管颜色字段、独立主题文件、验证/撤销|不改既有布局、快捷键、认证；回读、冲突、回滚验证|
|P3 已完成 SDDM 离屏 test-mode→VM|固定组件临时测试主题，不接触认证|VM 非真实账号、键盘/无障碍、多屏/高 DPI、动效与失败回退；无系统认证改动|
|P4 Hyprland + GNOME 动态|受版本约束的 layer-shell 与 Shell user extension|实际 compositor 协议、局部 input region、无键盘焦点、Shell 启停与锁屏停机、资源评估|
|P5 3D World|内置原始 scene renderer 与固定参数|本地预览可交互，预算和降级、GPU/CPU 实测后再接宿主|

验证至少包含 GNOME 当前发行版、Plasma 6 Wayland+SDDM、Plasma6 X11（若发行版仍支持）、Hyprland/Omarchy 各一套独立快照 VM；记录实际 compositor/display manager/Qt/桌面版本。测试高 DPI/双屏、插拔、恢复默认、恢复已有主题、手动改设置、崩溃/中断、权限不足、无 display/session、锁屏/注销/休眠、长期电池/CPU/GPU。没有环境时仅做单元、fixture、CLI 测试，不将生成文件或 mock 成功描述为实际 GUI 渲染、桌面安装或真实登录成功。

## 6. 四个同类项目提供哪些可借鉴机制

四个项目根代码许可证均已核对为 MIT。只借鉴公开设计、采用独立原创实现，不复制源码、图片、品牌或预设；第三方素材权利仍需独立核验。

- [Scene](https://github.com/InsaneArts/Scene)：逐应用变更预览、独立主题文件/最小设置项、恢复保留手动修改和 agent 创作。景匣应把视觉世界/昼夜/安全动作映射到 palette 与 adapter，而不是仅调颜色。[LICENSE](https://github.com/InsaneArts/Scene/blob/main/LICENSE)
- [Deskworlds](https://github.com/chaseleantj/deskworlds)：本地浏览器 WebGL2/Three.js 场景和独立 wallpaper host，按可见性/电池暂停。景匣先做自己的轻量动效与安全热点，后续可信 native renderer 托管 3D 世界。[LICENSE](https://github.com/chaseleantj/deskworlds/blob/main/LICENSE)
- [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin)：主题库、验证 ZIP、恢复原生外观；其深入应用 UI 的做法涉及 CDP 注入，景匣不移植该机制；没有公开 API 的应用只预览或手动设置。README 对人物/IP 素材另有权利界限。[LICENSE](https://github.com/Fei-Away/Codex-Dream-Skin/blob/main/LICENSE)
- [Aether](https://github.com/omacom/aether)：感知颜色空间聚类、可锁定/调整色板、Omarchy 主题管理。景匣的独立实现从 1.3 图像提取双配色、编辑、对比度检查及 CLI 导出，未来只对真实 Omarchy 环境走其专用 adapter。[LICENSE](https://github.com/omacom/aether/blob/main/LICENSE)

应用格式参考：[VS Code Color Theme](https://code.visualstudio.com/api/extension-guides/color-theme)、[contributes.themes](https://code.visualstudio.com/api/references/contribution-points#contributes.themes)、[kitty.conf](https://sw.kovidgoyal.net/kitty/conf/)、[kitty themes](https://sw.kovidgoyal.net/kitty/kittens/themes/)。

当前 Qt Quick smoke test 在隔离 Qt6/PySide6 6.8.3 中实际渲染并验证了昼夜图、12Hz opt-in 动效、隐藏停止、局部 light 热点、空白点击无动作、登录实验台无热点及凭据字段。截图位于 tests/fixtures/Tidal-Radio-Login-Lab.jpg；仍不能据此声称 Plasma WallpaperItem 宿主或 SDDM 登录验证。
