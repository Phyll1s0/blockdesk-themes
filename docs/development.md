# 在 Mac 上构建景匣

从仓库根目录运行文中的命令。想使用应用，直接看[安装步骤](../README.md#安装景匣)。本页只在新目录构建和测试，保留现有安装。

## 目录

| 目录 | 从哪里读起 |
| --- | --- |
| [macos](../macos/) | [桌面进程入口](../macos/main.swift)。[Desktop](../macos/Desktop/) 管理桌面窗口、菜单和显示器，[Dock](../macos/Dock/) 管理程序坞行为，[Scene](../macos/Scene/) 提供共享的绘图和主题模型 |
| [macos/World](../macos/World/) | [场景与应用图鉴](../macos/World/WorldCanvas.swift)、菜单、地图、轮盘、切换与自动返回 |
| [macos/Session](../macos/Session/) | 登录启动、验证后播放和本地短片。桌面默认素材在 [Resources](../macos/Resources/)，来源见[美术说明](art.md) |
| [pack](../pack/) | [管理窗口](../pack/Scene.swift)、[导入引擎](../pack/engine.py)、[主题格式与兼容层](../pack/worldpack.py)和[应用适配器](../pack/adapters/) |
| [scripts](../scripts/) | [安装与升级](../scripts/install.py)、[命令行入口](../scripts/scenepack) |
| [skills](../skills/) | [创作 Skill](../skills/scene-pack/)、[旧版桌面格式](../skills/blockdesk-theme/) |
| [examples](../examples/) | [枫丹](../examples/fontaine/)、[璃月](../examples/liyue/)、[车站](../examples/roscaelifer/)的素材清单和制作脚本 |
| [demo](../demo/) | [可交互的离线演示](../demo/channel/)与导出工具 |
| [tests](../tests/) | 主题校验、导入、回退和原生界面测试 |

[独立的主题馆仓库](https://github.com/Phyll1s0/scene-pack-themes)保存站点和下载索引。公开主题包放在该仓库的 Releases。个人录屏、导入历史、应用列表和本机测试输出不要提交到源码库。

## 构建

需要 macOS 14 或更新版本、Xcode 命令行工具和 Python 3.9 或更新版本。用当前芯片架构编译并在本地签名。每次构建请使用新目录。

```sh
out="$(mktemp -d)"
bash pack/build.sh "$out"
codesign --verify --strict --deep "$out/景匣.app"
python3 -IB "$out/scene-pack/scripts/scene.py" check "$out/景匣.app/Contents/Resources/Worlds/Starport.scenepack"
```

结果在 `$out` 中，有 `景匣.app`、独立的 `scene-pack` 目录和 `scene-pack.zip`。根目录的 `build.sh` 只构建兼容的桌面组件，完整构建会把它放进景匣。正常安装只用上层的 `install.sh`。

只分发创作工具时，运行 `bash pack/build.sh --skill-only ./skill-out` 即可得到包含脚本、示例和预览源码的 `skill-out/scene-pack.zip`。构建和出图都使用新目录。仓库中的 Skill 入口还引用同一仓库的引擎，直接复制 `skills/scene-pack` 会漏文件。

## 分平台打包

一个 GitHub Release 对应一个平台。同一平台的应用、配套 Skill 和校验文件放在一起。三个平台各自决定版本号和发布时间。旧的 `v1.10.3` 及更早的下载地址继续有效。

| 平台 | 标签格式 | 标题示例 |
| --- | --- | --- |
| Mac | `macos-vX.Y.Z` | 景匣 1.11.0 · macOS · Apple 芯片 |
| Linux | `linux-vX.Y.Z` | 景匣 X.Y.Z · Linux |
| Windows | `windows-vX.Y.Z` | 景匣 X.Y.Z · Windows |

在前面的 Mac 构建完成后，运行下面三行。脚本从应用读取版本，从可执行文件识别 `arm64`、`x86_64` 或 `universal`。它在本地打包并核对解压后的签名、桌面组件架构、Skill 内的引擎和预览素材。已有同名目录时会停止。它不会创建 Git 标签或上传文件。

```sh
releases="$(mktemp -d)"
mac="$(python3 -IB scripts/release_macos.py "$out" "$releases")" &&
  (cd "$mac" && shasum -a 256 -c SHA256SUMS-macOS-*.txt)
```

例如，1.11.0 在 Apple 芯片上会生成目录 `macos-v1.11.0/`，其中只有三份文件。

- `ScenePack-macOS-1.11.0-arm64.zip` 给使用主题的人。
- `ScenePack-Skill-macOS-1.11.0.zip` 给制作主题的人。
- `SHA256SUMS-macOS-1.11.0.txt` 同时校验两个压缩包。

准备正式发布时，把该目录名用作标签，指向通过测试的提交。标题中写明平台和芯片，说明中列出最低系统版本、签名和公证状态。上传这三份文件后，从发布页下载并复核，再更新 README 表格中对应平台的直接链接。试用包请标为预发布。各平台的下载按钮都应链接到具体发行版，仓库的 `/releases/latest` 可能指向另一平台。

### Mac 怎样检查更新

景匣首页的版本号取自正在运行的管理窗口。点开可以核对桌面进程的版本号和构建号。`scenepack version` 查看「应用程序」里安装的版本，`scenepack status` 的 `appVersion` 和 `appBuild` 分别是桌面进程启动时读到的版本号和构建号。若刚替换了应用，桌面仍报告旧版或缺少这些字段，重启景匣桌面后再核对。

只有点击「检查 Mac 更新」才会查询 [GitHub Releases](https://github.com/Phyll1s0/scene-pack/releases)。景匣按版本号比较已发布的 Mac 安装包，接受当前架构和通用包，兼容以前的 `vX.Y.Z` 和 `ScenePack-Mac-arm64.zip`。草稿、预发布、缺少安装包和上传中的版本都会跳过。请求只读公开发布列表，不会发送桌面设置、应用清单或主题文件。若分页查询中断，界面会提示重试。

## 测试

接着在同一个终端里执行。可选的 `jsonschema` 用来检查格式和示例。Chrome 连接测试需要 Node.js。原生界面测试需要已登录的图形会话。

```sh
python3 -m venv "$out/venv"
"$out/venv/bin/python" -m pip install jsonschema
export SCENEPACK_TEST_MOV="$PWD/demo/art/lock.mov"
export SCENEPACK_TEST_SKILL="$out/scene-pack"
export BLOCKDESK_ENGINE="$out/景匣.app/Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop"
"$out/venv/bin/python" -B -m unittest discover -s tests -p 'scene_*.py'
"$out/venv/bin/python" -B -m unittest discover -s tests -p 'chrome*.py'
"$out/venv/bin/python" -B -m unittest discover -s tests -p 'test_*.py'
bash tests/app_studio.sh "$out/景匣.app"
bash tests/worlds.sh "$out/景匣.app"
bash tests/scene_preview.sh "$out/scene-pack.zip"
bash tests/check.sh
bash tests/motion.sh
bash tests/connections.sh
bash tests/studio.sh
bash tests/header.sh
bash tests/gate_clip.sh
bash tests/movie_preview.sh "$SCENEPACK_TEST_MOV"
```

独立试用的测试会解压 Skill，制作一个新的四时段主题，验签试用窗口，检查六种画面里的 30 个落点。已安装 Playwright Core 和 Google Chrome 时可运行 `SCENEPACK_EDITOR_TEST=1 bash tests/scene_preview.sh`，继续测试离线拖框、键盘、导出、重新打包和新按钮位置。详见[两轮试做](skill-trial.md)。

如果有两套完整的桌面包，还可以按[璃月示例](../examples/liyue/)做隔离切换。测试使用临时的用户目录、访达状态、终端设置和应用配色文件。系统权限、用户实际看到的锁屏和浏览器扩展的首次授权需要另行实测。

## 继续阅读

[使用指南](guide.md) · [应用和回退](../pack/README.md) · [主题格式](../skills/scene-pack/references/format.md) · [清单 Schema](../skills/scene-pack/references/manifest.schema.json) · [原生界面](mac-game-ui.md) · [分时开门实验](../examples/timed-entry/) · [设计参考](research.md) · [旧版组件](legacy-workshop.md)
