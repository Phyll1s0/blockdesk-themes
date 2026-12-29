# Blockdesk Themes

**用一句话设计 Mac 的交互桌面。** 这套开源工具包括 [Codex Skill](skills/blockdesk-theme/SKILL.md)、[主题制作脚本](skills/blockdesk-theme/scripts/theme.py)、[单文件格式](skills/blockdesk-theme/references/format.md) 和可自行编译的 Swift / AppKit 桌面「湖畔工坊」。

> 用 $blockdesk-theme 帮我做一个深空观测站。暗色钛金属，冰蓝轮廓，少量紫光。点星图进浏览器，点设备箱打开文件夹。先给我看看桌面和储物柜。

![轨道空间站，底部为示例程序坞](docs/orbit.png)

| 湖畔工坊 | 轨道空间站 |
| --- | --- |
| ![湖畔](docs/cabin.png) | ![轨道文件柜](docs/archive.png) |

## 从 Skill 开始

克隆项目，把整个 `skills/blockdesk-theme` 放入 Codex 的技能目录，新会话中使用 `$blockdesk-theme`。如果已经装过，先确认本地改动再更新。

```sh
git clone https://github.com/Phyll1s0/blockdesk-themes.git
cd blockdesk-themes
skills_dir="${CODEX_HOME:-$HOME/.codex}/skills"
mkdir -p "$skills_dir"
test -e "$skills_dir/blockdesk-theme" || cp -R skills/blockdesk-theme "$skills_dir/"
```

用 Python 3.9+ 就可以制作和检查主题文件。无需网络服务或 API 密钥。原生预览和应用需要下面的 macOS 主程序。Skill 将需求翻译成配色、场景与物件动作，脚本负责打包、校验和调用本机渲染器。

## 在本机预览

需要 macOS 14 或更新版本以及 Xcode 命令行工具。构建脚本使用本机架构和临时签名。没有可供直接分发的公证二进制包。构建和预览使用新目录。

```sh
bash build.sh
export BLOCKDESK_ENGINE="$PWD/.build/湖畔工坊.app/Contents/MacOS/Workshop"
tool=skills/blockdesk-theme/scripts/theme.py
python3 "$tool" new aurora.blockskin --name 极光 --colors 081325 102F41 6CFFE1 B494FF ECFFFF
python3 "$tool" check aurora.blockskin
python3 "$tool" preview aurora.blockskin .build/aurora
open .build/aurora
```

预览使用固定的示例图标和测试文件夹。检查三个分辨率的画面、光照、物件提示、文件柜和 Dock。没有启动登录项或改变程序坞设置。可以直接试用 [轨道空间站](examples/orbit.blockskin)、[紫夜星轨](examples/violet.blockskin) 或 [熔金观测台](examples/ember.blockskin)。

## 换一整个场景

需要更大的变化时，用你有权分享的 PNG 替换场景，再为图上物件标出可点的矩形。示例坐标与仓库中的 Orbit.png 对齐。换底图后需依据新图片重新定位。最终的 .blockskin 可独立传递，内含图片和交互配置。公开之前请确认图片及其元数据不含私人信息。

```sh
python3 "$tool" new station.blockskin --name 星港 --png Orbit.png --zones examples/zones.json
python3 "$tool" preview station.blockskin .build/station
```

[格式说明](skills/blockdesk-theme/references/format.md) 介绍坐标、可用动作和尺寸限制。v1 自定义主题复用合金控件的结构，可调整五种颜色、场景、点击位置和对应动作。原版木质控件保留在内置湖畔主题中。想改变控件形状和动画，可从 [OrbitRail.swift](OrbitRail.swift) 和 [Cabinet.swift](Cabinet.swift) 扩展。主题文件不能运行代码。

## 在日常桌面使用

可以先运行 `open .build/湖畔工坊.app --args --desktop --no-system-change`，本次启动会保留系统 Dock 设置。退出后，将应用复制到「应用程序」再打开，便于登录项保持稳定。首次启动不会自行开启登录项。小屋菜单提供登录开关。

正常运行时，两块屏幕的工坊 Dock 在切换到其他应用后自动收起。指针贴近相应屏幕底边时浮出，离开后收回。不会安装全局键盘记录器。系统 Dock 保持运行。工坊会临时设置当前用户的 `autohide` 和 `autohide-delay`，将原生 Dock 的触底延时设为 86400 秒，应用及还原时系统程序坞会短暂重启。该延时是系统偏好的变通办法，特殊手势、系统升级、受管理的配置或独占全屏可能改变结果。可从「Dock 与显示器」取消此设置。

| 操作 | 入口 |
| --- | --- |
| 切换桌面、导入主题或上一步 | 菜单栏小屋 → 桌面风格 |
| 进入或离开场景 | ⌃⌥L，也可点右侧木箱或飞船 |
| 临时呼出或收起 Dock | ⌃⌥D |
| 启动或切换前四格 | ⌃⌥1 到 ⌃⌥4，跟随本机排列 |
| 固定和排序 | 拖入 .app、右键固定或拖动图标 |
| 查看交互位置 | 进入场景后按 H |
| 打开储物柜 | 点文件夹，或在场景里按空格。单击文件夹进入，双击文件打开，⌘F 过滤，Esc 关闭 |

主屏场景覆盖桌面图标，文件仍由 Finder 管理。初始列表读取本机程序坞和已运行的普通应用，编辑只保存在工坊。第三方应用内部、访达本身、锁屏和开机验证界面保持原样。储物柜使用普通文件夹访问权限。

桌面风格也可由命令行切换。运行中的工坊会刷新场景、Dock 和储物柜，未运行时会记住选择。导入文件前会检查格式。工坊保留最后导入的主题和上一个选择，原始主题文件请单独保存。

```sh
python3 "$tool" apply aurora.blockskin
python3 "$tool" undo
python3 "$tool" switch orbit
python3 "$tool" switch lake
```

## 撤销与测试

- 小屋 → 暂停工坊并还原系统 Dock，或退出。卸载前先取消登录项。原程序坞固定列表不会被重写。
- [还原助手](DockSession.swift) 在主进程退出后按键恢复原值，保留检测到的手动修改。在系统同时中断两个进程的情况下，下次重新运行再正常退出以完成恢复。紧急情况下可用 ⌥⌘D 切换系统 Dock，也可以到系统设置手动调整。
- `bash tests/check.sh` 验证双屏触底、模拟偏好恢复、异常退出、主题打包、格式拒绝和预览。测试不会改系统 Dock。单独的 [窗口测试](tests/rail.swift) 会短暂显示示例面板。
- [场景创作记录](ART.md) 提供两张底图的制作说明。MIT 许可涵盖项目中可授权的代码、文档和素材。软件商标及预览中的系统和第三方应用图标归各自所有者。主程序从本机加载应用图标。
