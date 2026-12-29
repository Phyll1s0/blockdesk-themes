# ScenePack for Linux · 景匣 Linux 预览版

目前是 **GNOME 42+ 静态墙纸与 Chrome 组件的 Linux 初版**，不是完整 macOS 桌面宿主。沿用 `scene.pack/1` ZIP、1.3 桌面 JSON 和原有校验/事务格式，不更改现有 Mac 代码或主题包。

| 组件 | 现阶段支持 |
| --- | --- |
| 桌面 | GNOME 浅/深色静态墙纸、自动随系统设置或按包中的 `look` 固定昼夜、保留原配置并撤销 |
| Chrome | 原有三个本地组件导出，可在 Chrome 手动加载、检查与撤销导出 |
| 热点/昼夜 | 本地独立 HTML 预览，只模拟动作，不启动任何应用 |
| Finder、终端、动态 Dock、动效、锁屏 | 尚不支持，不修改对应 Linux 应用或系统配置 |

## 快速开始

需要 Linux、Bash、Python 3.9+。GNOME 墙纸需要 GNOME 42+、GSettings schema、系统 Python 的 PyGObject（Debian/Ubuntu 为 `python3-gi`）及当前用户登录的 GNOME 桌面会话。没有 GNOME 时仍可打包、检查、预览、导出 Chrome。请勿使用 sudo 运行景匣。

从本分支源码运行，无需编译：

```sh
git clone --branch linux-port --single-branch https://github.com/Phyll1s0/blockdesk-themes.git
cd blockdesk-themes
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
/usr/bin/python3 -I -B -m unittest discover -s tests -p 'test_linux.py'
python3 -I -B -m unittest discover -s tests -p 'scene_*.py'
```

Linux 测试覆盖真实 CLI 的示例包、预览、无桌面时的拒绝、Chrome 导出/核验/撤销、安装链接冲突，以及 Gio 的内存 GSettings 后端中的应用、重复导入、恢复默认值、手动改动及失败回滚、固定昼夜。不依赖真实用户桌面或修改其他账户；实际 GNOME Shell 的视觉效果与持久 dconf 会话仍需实机验证。
