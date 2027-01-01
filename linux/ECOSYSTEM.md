# 景匣 · One pack, one world（Linux 生态实验）

景匣要做到的不是另一款壁纸软件，而是一种 **可创作、分享、切换的完整桌面设计语言**。
这一分支使一份现有 ScenePack 成为 Linux 原生会话和跨应用导出的单一输入。无需另造不兼容的文件格式。

## 真实运行截图

**白天：原生 Sway 输出及 GTK layer-shell 底栏。** 背景和四个 hotbar slot 使用同一个包里的素材。
![Native daytime session](../tests/fixtures/Wayfarer-native-day.png)

**夜晚：同一 Sway 进程切换时相，原生 inventory 窗口及工作区 2。** 这是精简 CI 容器，所以只有已安装的 Foot 相关应用，不是假造应用列表。
![Native nighttime inventory](../tests/fixtures/Wayfarer-native-night-inventory.png)

这两张 1280×720 PNG 来自 [成功的实际 Wayland 集成 CI](https://github.com/Phyll1s0/scene-pack/actions/runs/52801175194)，
代码 commit `d4354adf11ca6ee933c54f580162c3d331044deb`，artifact 18260349574（ZIP SHA256
`aeed9e41c20cb08fc47ae51a31325350dfbdb7ba8dfc9c868b4946a8f3c09afb`）。
已下载、核对 ZIP 摘要、逐张验证 PNG 尺寸并目视检查，未修改图像；不是网页/Qt mock。

## 体验

[Blockwild · Wayfarer.scenepack](../tests/fixtures/Blockwild-Wayfarer.scenepack) 是普通的 `scene.pack/3`，由原创方块世界、昼夜图、五角色配色、12 张
原创日夜 Dock/slot/应用图标、文件类型外观、Finder/终端/Chrome 素材组成。
它不是 Minecraft 原版素材，不包含任何游戏音频或代码。macOS 仍可以读这个包；Linux 仅激活实际支持的部分。

```sh
# 在仓库根目录，任选一种；只创建新包，不改系统
./linux/scenepack ecosystem demo /tmp/wayfarer.scenepack
./linux/scenepack ecosystem plan /tmp/wayfarer.scenepack
# 导入一次，生成覆盖清单和内容摘要、四时相、图标、十种 app 配色、Chrome 与 Qt/Plasma 导出
./linux/scenepack ecosystem prepare /tmp/wayfarer.scenepack /tmp/wayfarer-import
# 可选：PySide6 原生预览，与同一份已生成的四时相数据一致
./linux/scenepack world preview /tmp/wayfarer-import/assets
# 或直接导入并启动新的原生 Wayland 会话；单条命令，无需逐项配置
./linux/scenepack ecosystem launch /tmp/wayfarer.scenepack /tmp/wayfarer-session
# 在另一个终端调时间（预览模式，不改系统时钟）
./linux/scenepack world set /tmp/wayfarer-session 17:30
./linux/scenepack world set /tmp/wayfarer-session auto
./linux/scenepack world catalog /tmp/wayfarer-session
./linux/scenepack world exit /tmp/wayfarer-session
```

需要已有 Wayland 或 X11 外层图形会话。Debian trixie 依赖：`python3 python3-pil python3-gi python3-gi-cairo gir1.2-gtk-3.0 gir1.2-gtklayershell-0.1 librsvg2-common sway swaybg foot wofi grim fonts-dejavu-core fonts-dejavu-mono`。
不以 root 运行；不安装或替换你的桌面。退出独立会话即回到原桌面，可在确认进程已退出后删除自己创建的新目录。
无显示器环境可用 `--headless` 测试。若不具备 GTK layer-shell，则明确拒绝启动 ecosystem，不将静态图冒充完整会话。已存在的 world run 保持原有行为。

## 同一份创作输入

```text
原 .scenepack v1/v2/v3 / legacy .blockskin
   └─ pinned snapshot + strict archive validation (allowlist, SHA256, limits)
      └─ scene data + authored role palette + bar artwork
         ├─ local clock → dawn / day / dusk / night
         ├─ true Sway surface + native window borders + native upper bar
         ├─ native GTK layer-shell bottom hotbar + reserved work area
         ├─ native GTK searchable app inventory + fixed world controls
         ├─ Foot / Wofi per-phase profile; scoped icon theme
         └─ plan → manual exports / selected adapter transaction → verify / undo
```

- Mac v2/v3 的 `apps/palette.json`（scene.colors/1）具有优先权，不再从壁纸重新猜测已经创作好的色板。
  Linux 导出副本会调整不满足 4.5:1 文字对比度的颜色，原包不动。通用日夜色板共享给 native shell、Foot、Wofi、GTK 及各应用格式。
  黎明与黄昏使用派生色和实际图像混合，自动时相跟随本地系统时间。
- 包可以提供日/夜 `bar-dock`、`bar-slot`、`bar-terminal`、`bar-grid`、`bar-settings` 等已验证 PNG。
  新 hotbar 直接用这些原创像素图、缺失图则用语义图标，并在时间切换时更新。
  当前不解析 Mac 原生 Dock 的几何布局、应用专属 bundle ID 或任意脚本。GTK inventory 使用真实 GUI 窗口，不是壁纸上画一个假列表。
- 点击 hotbar 的 Terminal、Inventory、World、Time 和工作区按钮执行固定可信的本地控制；inventory 从本机已安装的 desktop entry 获得应用列表，搜索后由用户主动启动。
  需宿主 D-Bus activation 或 Terminal=true 的条目明确禁用。原安装应用可能复用自身进程或访问用户权限内文件；嵌套会话不是进程安全沙箱。
  因隔离 XDG data，系统安装的应用可以列出，用户私有 desktop entries 不自动复制。
- 每个新会话有独立 XDG config/cache/state/data；标准图标主题安装到该会话内部，不改变 host。
  文件管理器和所有 app 的内部 UI 不能通过 compositor 强制变成同一个游戏界面。应用不公开样式接口时仅能保留原样。

## 覆盖范围与事务

`ecosystem plan` 逐项列出 package/derived/absent 来源和 native-session / export-only / manual / select-and-apply / preview-only / unsupported 状态；
导入/启动输出的 `ecosystem.json` 还列每个生成文件的 SHA256 和实际导出路径。清单不是一项“全系统支持”的声明。

| 层 | 本分支 |
|---|---|
| Boot/Plymouth/GRUB | 未实现。必须另行审核管理员配置，不能让下载包修改引导。 |
| Greeter / 登录管理器（SDDM、greetd、GDM） | Qt 原生背景导出实验；真实认证和登录保持系统原样，不声明可生产部署。 |
| 已登录会话的安全锁屏 | 不等于 greeter 或开机动画；仍使用系统或 compositor 的安全锁屏器，未实现生产级 lock renderer，不模拟认证。 |
| Compositor / shell | 独立 Sway；本地时相联动，真实 workspace/窗口/边框/上栏 + GTK layer-shell 底栏。 |
| 应用目录 / 快捷操作 | 原生 inventory 与 hotbar；固定控制及本地可见 app。 |
| App 内部视觉 | 有公开主题接口时输出主题；10 格式导出，已知/显式本地 adapter 可选事务。 |
| 文件/图标 | 原生 Freedesktop 图标导出与私有会话使用；保留未匹配的系统图标，不修改桌面项/文件标签或 Finder 原始素材。 |
| Chrome | 一包生成真实可信模板的本地组件；仍须在浏览器手动加载，不注入已运行的 profile。 |
| Notifications / system tray / audio / OS-wide login | 未实现；不是完整替代桌面发行版。 |

对日常宿主应用的改动是**单独显式选择**的安全事务，不能在未知环境自动覆盖个人配置：

```sh
./linux/scenepack ecosystem plan /tmp/wayfarer.scenepack --phase night --apps kitty vscode
# 检查所有目标，复制 ecosystem plan 的 digest。必要时 --target adapter-id=relative/config。
./linux/scenepack ecosystem apply-apps /tmp/wayfarer.scenepack --phase night --apps kitty vscode --expect <digest>
# 再使用已有 app journal，读取实际摘要、验证、撤销；保留冲突的个人修改
./linux/scenepack apps history
./linux/scenepack apps verify <transaction-id>
./linux/scenepack apps undo <transaction-id>
```

只有精确的 pack SHA256、phase、选中的 adapter 及配置摘要都相符才能应用。未知应用通过原有 `apps inspect`、
`apps draft-adapter`、`--adapter` 提供本地审核的声明式颜色映射；不从主题包执行代码或读取包提供的任意路径。
已有 adapter 只改受管字段，写入前保存原文件、失败自动恢复，其他用户修改冲突时拒绝覆盖。
导出文件使用可信仓库模板；禁止在 portable archive 中放入可执行主题。宿主已打开的程序不会随时相被强制热重启。

## 为什么不是换一套现成 Linux rice？

KDE 的 [Global Themes / Plasma](https://develop.kde.org/docs/plasma/) 支持面板、图标、色板、九宫格 SVG、锁屏等组件；
[Omarchy](https://omarchy.org/manual/making-your-own-theme/) 的主题数据也可以定义 compositor、shell 和应用主题；
[Noctalia](https://noctalia.dev/) 验证了统一 shell、compositor、文件管理器和 greeter 的价值。
ScenePack 的区别应是 **从一张自创的世界素材和统一角色语义出发，低门槛生成整个设计系统、跨平台分享、明确能力映射和回滚**，
而不是又做一份只能在一套固定 Linux 发行版上生效的配置文件夹。

下一阶段仍应该把 pack schema 的扩展保持向后兼容，以可信的可重用组件来定义窗口、启动器、文件入口、通知、托盘、登录/锁屏、自己的 shell 主题；
各端按能力使用同一套设计语言，而不是把操作系统安全界面或任何第三方程序硬伪装成自己的 UI。

## 验证

本地：
```sh
/usr/bin/python3 -B -m unittest discover -s tests -p 'test_ecosystem.py' -v
```

实际 compositor 集成：`python3 -B tests/ecosystem_native_smoke.py --shots /tmp/native-shots`
（non-root、真实 Unix socket、native dependencies）。[分支 GitHub CI #2](https://github.com/Phyll1s0/scene-pack/actions/runs/52801175194) 已成功验证：

- 普通 ScenePack v3 和旧包的 CLI 导入、覆盖清单、源 SHA256、拒绝恶意 ZIP/符号链接，以及 Kitty 配置事务逐字节撤销。
- 原生 Sway/wlroots headless、GtkLayerShell hotbar 实际 mapped、窗口避开其独占工作区；真正 Foot 客户端及 GTK inventory 窗口，工作区变更反馈。
- 同一 compositor PID 及时相更新、日/夜原始 terminal slot artwork SHA256、共享角色色、原生截图发生变化；外层 XDG 目录未被修改。
- 本地全部 40 项 Python 单元/集成测试通过（其中新 5 项）；原生 GTK3 Freedesktop 图标读取测试通过。

真实 compositor 用的是软件渲染的 headless 模式，不等于实体 GPU/多屏实机。
实体外层 display、多屏、生产登录、硬件及任意第三方 app 的实际 UI 仍需用户在独立 Linux 测试机验证。
