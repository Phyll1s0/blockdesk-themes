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
