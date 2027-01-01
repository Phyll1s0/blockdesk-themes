# 景匣 · World Session（Linux 原生桌面实验）

![原生 Qt 6.8.3 的四时相截图，非真实合成器截图](../tests/fixtures/Blockwild-Clock-Contact-Sheet.jpg)

以前 Linux 只改现有桌面的一些配置；这条路线增加**独立、真正由 Wayland compositor 管理窗口的桌面会话原型**。不需要重新写 Linux 内核，也不劫持现有桌面。它有两种独立的使用方式：

* Qt 工作室：只预览同一套时间、场景素材及组件角色色，安全测试所有时刻，650 ms 实际渐变。
* Sway 会话：在当前 Wayland 或 X11 会话内创建另一个 compositor，或明确指定 headless 测试。Sway 原生管理窗口/工作区/边框，swaybg 创建原生背景，swaybar 创建工作区与状态 panel，Foot 和 Wofi 是真正独立的 Wayland 客户端。真实 headless compositor 已在独立 GitHub Actions 环境验证。实体 Wayland/X11 图形会话仍待测试，详见下文。

## 1 · 先体验

需 Python 3.9+、Pillow。原生 Qt 预览另需 PySide6 QtWidgets（如隔离 Python virtualenv 中安装 `Pillow` 与 `PySide6-Essentials`）。不要用 sudo 运行景匣。

```sh
./linux/scenepack world prepare /tmp/blockwild-assets
./linux/scenepack world preview /tmp/blockwild-assets
# 如果 PySide6 安装在 virtualenv / 自己的 Python 中：
python -I -B linux/world_session.py preview /tmp/blockwild-assets
```

内置 Blockwild 使用原创等距像素方块几何；未使用 Minecraft/原神的游戏资产、音频、素材或代码。日照、天空、建筑灯光、水面及 UI 角色色统一变化。也可给已有合法包生成四阶段：

```sh
./linux/scenepack world prepare /tmp/radio-assets --pack Tidal-Radio.scenepack
./linux/scenepack world preview /tmp/radio-assets --time 18:00
```

旧包没有黎明/黄昏图片时，由验证后的日/夜图缩放及插值生成，保留原包不变。没有新增不兼容的 pack schema；`scene.world/1` 是本地导出数据，不是可执行主题包。每阶段包含离散静态图、五角色色板、受限终端及菜单样式。没有网络服务，也没有需要动画才能工作的静态 fallback。

## 2 · 时间控制

| 本地时间 (24h) | 时相 |
| --- | --- |
| 05:30–07:59 | Dawn |
| 08:00–16:59 | Day |
| 17:00–19:59 | Dusk |
| 20:00–05:29 | Night |

每次 tick 重新读取本地 wall clock，时间跳变、时区调整或恢复唤醒不会积累帧时间漂移。当前时相为固定默认表（不是天文日出/日落）。预览时可手动设置 `HH:MM` 或恢复 `auto`；不修改操作系统时钟。阶段不变时不重新生成图像或应用颜色。当前 Sway 背景在阶段边界离散更新，650 ms 渐变仅由 Qt 工作室及选择 motion 的共享 QML 壁纸 renderer 提供，不声称 Sway 壁纸无缝渐变。

原先的 `export-plasma` 现在也生成黎明/黄昏图及同一时间表；KDE 墙纸设置新增 **Follow local clock (four phases)**。登录背景组件默认读取时钟，实验窗口保留手动预览切换。原先系统配色/手动昼夜选择保持兼容。真实登录管理器、锁屏认证、PAM、用户列表、自动登录未修改；不提供生产 greeter 安装器。

## 3 · 启动独立桌面

目标为兼容 Sway 1.10.1、wlroots 0.18.2 的发行版。需安装 Sway、swaybar、swaymsg、swaybg、Foot、Wofi、Grim、字体及 Pillow；Debian trixie 的包名为 `sway swaybg foot wofi grim fonts-dejavu-core fonts-dejavu-mono python3-pil`。请在开发测试 VM 中先验证，不将此实验用作主要桌面。景匣不安装这些系统软件。

```sh
# 从普通 Linux 用户的图形终端启动；不使用 sudo，不触及 DRM/TTY/登录管理器。
./linux/scenepack world run /tmp/blockwild-session
# 或用包内合法日夜素材和颜色派生四阶段：
# ./linux/scenepack world run /tmp/radio-session --pack Tidal-Radio.scenepack
```

在嵌套窗口获得焦点后：

| 快捷键 | 原生功能 |
| --- | --- |
| Super+Enter | 打开 Foot（新窗口使用当前时相配色） |
| Super+D | 原生 Wofi 菜单：终端、时间、工作区 |
| Super+1…9 | 切换工作区 |
| Super+Shift+1…9 | 将当前窗口移到工作区 |
| Super+方向键 | 窗口焦点 |
| Super+Shift+方向键 | 移动窗口 |
| Super+Shift+Space | 浮动/平铺 |
| Super+F / Super+Q | 全屏 / 关闭窗口 |
| Super+Shift+E | 退出**独立会话** |

与正常桌面进程一样，焦点、快捷键是否由外层宿主转发仍需实际机器验证。菜单只允许固定的本地动作，主题包不可提供命令。普通应用可从自己的终端启动；该会话**不是进程级安全沙箱**，任何人手动运行的应用仍可能访问自己有权限的文件。现有打开的第三方应用不会被强制热改颜色；Foot 与 Wofi 新实例读取当前相位专用配置，原用户配置保持不变。

另一个终端可控制这一会话：

```sh
./linux/scenepack world status /tmp/blockwild-session
./linux/scenepack world set /tmp/blockwild-session 17:30
./linux/scenepack world set /tmp/blockwild-session auto
./linux/scenepack world workspace /tmp/blockwild-session 2
./linux/scenepack world terminal /tmp/blockwild-session
./linux/scenepack world screenshot /tmp/blockwild-session /tmp/blockwild.png
./linux/scenepack world exit /tmp/blockwild-session
```

退出后，仅创建的私有会话目录保留配置、素材与诊断日志，未写入 `~/.config` 或宿主 compositor。确认会话退出后可手动删除自己创建的目录。下次请使用新的目录；默认拒绝覆盖。路径必须是真实绝对路径、无符号链接；仅允许安全字符（含空格的路径不适用），短路径可避免 Unix socket 路径长度限制。

## 4 · 组件边界

| 层 | 新实现 / 仍待验证 |
| --- | --- |
| 时钟 | Python 纯函数、四时相、文件原子替换、明确 auto/preview；Qt 工作室实际运行 |
| 原生 Composer | 独立嵌套 Sway/wlroots 原型（Wayland/X11 host、headless pixman），不启动 DRM/TTY；headless 实际输出和 IPC 已在 CI 通过；图形嵌套待验证 |
| Panel | Sway 原生 bar 配置、工作区状态、角色色、真实时间和可选只读电池百分比；headless 原生 bar 运行和相位颜色读回通过 |
| Window decoration | 原生 Sway client border/titlebar 色和 focus/urgent、边距、分屏、浮动、窗口移动；真实窗口与工作区 headless 测试通过；全部快捷键和图形交互待验证 |
| Launcher + terminal | Wofi dmenu 固定动作、Foot 独立配置；四阶段 Foot 配置经 Foot 1.21 真实校验，CI 打开两 Foot 客户端；Wofi 实际交互待验 |
| 壁纸 / 登录背景 | 现有实际 Qt Quick 共享 QML renderer 四阶段、手动模式、可选渐变、隐藏暂停及无认证界面；真实 Plasma/生产 SDDM 仍未验证 |
| 应用 / 图标 | 原 linux-port 的通用可逆 adapter、10 格式和 Freedesktop 原生图标导出保留；不承诺任意程序 UI 热更新 |
| 未做 | GNOME Shell/KWin 真机扩展、完整独立登录 session、真实锁屏、系统通知中心、托盘/音量控制、多屏热插拔、GPU 功耗、真实游戏 3D 世界 |

Sway IPC 使用公开的 [Sway IPC v1.10.1](https://github.com/swaywm/sway/blob/1.10.1/sway/sway-ipc.7.scd)、[bar runtime command](https://github.com/swaywm/sway/blob/1.10.1/sway/commands/bar.c)、[bar colors](https://github.com/swaywm/sway/blob/1.10.1/sway/commands/bar/colors.c)、[client border update](https://github.com/swaywm/sway/blob/1.10.1/sway/commands/client.c)（独立实现；未复制源码）。必须找到私有会话 socket，绝不猜测宿主 `SWAYSOCK`。所有 phase 颜色以本地数据派生，命令固定；IPC 部分拒绝则尝试恢复前一阶段，不将失败状态宣称已应用。未来如深入到真正的系统桌面层可维护一个专用 distro/session 稳定配置或使用 layer-shell 实现更连续的动态渲染，而非修改内核。

## 5 · 验证与复现

本次 Linux 云机 Debian 13.7，实际下载（不安装）并解包 Sway 1.10.1 / wlroots 0.18.2 / Foot 1.21 / Wofi / Grim；Sway headless 和 pixman 初始化成功后，云机拒绝建立 AF_UNIX socket（Python `socket(AF_UNIX)` 同样 EPERM）。本地云机真实 compositor 和 client runtime 无法完成；不能以配置文件或 Qt 界面截图替代。随后独立 CI 成功，见下。Sway 自带 `--validate` 也需要创建 server socket，故连该验证同样受限。四个 Foot 配置经真实 `foot --check-config` 成功。Qt 6.8.3 offscreen 测试真实渲染、四时间阶段、650ms 动画、手动→自动时钟跟随、模拟本地时钟跳变；共享 QML 实际使用四阶段背景文件并验证透明度结束、关闭动效回退及原热点逻辑。

```sh
python3 -B -m unittest discover -s tests -p 'test_*.py' -v
# 实际 Qt 预览
QT_QPA_PLATFORM=offscreen python3 -B tests/world_qt_smoke.py
# 真实 headless compositor；成功才算 native runtime 通过
python3 -B tests/world_native_smoke.py --shots /tmp/native-shots
```

最后脚本需要所有 native 依赖、Unix socket、普通用户、独立 runtime dir，启动真实 Sway/Wayland，打开两个真正 Foot 窗口、切换工作区、同一 PID 下更新相位/原生 bar 角色色，抓取真正 compositor 截图，退出并复查隔离配置。默认失败才返回失败；仅在明确 `--allow-unavailable` 且 socket 权限被拒绝时返回 77。**已完成的真实 native CI 验证：** [GitHub Actions run 52785329941](https://github.com/Phyll1s0/scene-pack/actions/runs/52785329941)，具体源码提交 `e394339ddaa17b20f067c30fc69ac1b4e54f6c52`，Debian trixie 容器、非 root，native job、截图上传、整个 workflow 均为 success。真实 headless compositor 脚本完成了上面列出的断言；本地另有 35 项 Python 测试（25 既有 + 10 新增）全通过。云机 AF_UNIX 限制不影响独立 CI。

CI artifact `native-wayland-screenshots`（ID 18254856992）包含 `Blockwild-native-day.png` 和 `Blockwild-native-night-window.png`，由真实 compositor 截图命令生成，1280×720；可从 run 页面登录下载。GitHub 返回 artifact SHA256 `7e11db1e5121cf1b9f766da2daa38802ef91d52774ae27f6cec7d3b80384330b`。匿名下载返回 401，本仓库未再次嵌入未经人工查看的截图；本页拼图仍明确只标记 Qt 预览。此结果不验证实体机嵌套 Wayland/X11 画面、登录、锁屏、全部交互、功耗或多屏。
