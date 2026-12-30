---
name: scene-pack
description: "为 Mac 景匣制作、升级、精简、预览或切换 .scenepack 主题，按用户选择适配桌面、访达、编辑器和聊天软件，或恢复原貌。适用于给出作品名、画面、配色或旧主题包的请求。"
---

# 景匣 ScenePack

先判断用户想拿到文件、在本机启用，还是把电脑恢复原样。只要文件就停在可导入的成品和检查结果。已有明确选择时直接沿用。

## 先做通用外观

从一句描述、现成图片或原包提炼场景和日夜色板。让桌面、访达和应用共享视觉线索。分享包只写素材和配色。适配程序、这台电脑装了什么、哪些应用被选中，都留在本机。

- 用户只给了作品名，按[静态主视觉](references/casting.md)核对辨识度和造型。有明确的空景、原版登录或仅配色要求时按要求做。制作完整桌面时保留画面、热点和访达日夜可读性，避免只交一张色卡。
- 想要沉浸式整套主题但没有指定软件时，按需问一次「通用外观之外，要不要重点适配哪几个常用软件？比如 VS Code、Codex 或聊天软件，也可以只做通用版。」问题不影响先做通用色板。已有选择、只要轻量文件或只修改某个组件时跳过这一步。
- 只为要使用的应用做细调。编辑器兼容同一套颜色键，阅读器共用纸面色和正文色。需要专用图片时优先复用已有素材。不要因支持更多软件而给每款软件各打包一张图。
- 要看本机支持情况，运行 `python3 scripts/scene.py apps`。只在本机配色与选择应用时用这份列表。说明哪些能直接写入，哪些需要用户导入，哪些只能使用通用描边。详见[应用配色与验证](references/applications.md)。

## 做出可打开的文件

从 Skill 所在目录执行下列命令。源码和发行版使用相同入口，需要 Python 3.9+。景匣 1.6 起可打开新版包，旧应用只支持 v1。安装前检查使用者的版本。已安装命令行工具时也可把 `python3 scripts/scene.py` 换成 `~/.local/bin/scenepack`。文件名和色值按用户的项目替换，输出用新路径。

**一份轻量配色**可以从一个强调色起步。也能给现有 PNG 取色，读回浅色与深色的正文对比度，再调整局部颜色。

```sh
python3 scripts/scene.py design dusk.scenepack --id dusk --name 暮色 --accent '#318E9C'
python3 scripts/scene.py palette --image desktop.png --out colors.json
```

**一套交互桌面**先按[画面与热点](references/visual.md)标出真实物件。日夜图同一机位，访达浅色和深色各看一次文件名和选中行。取色来自当前画面，颜色和动效可在景匣里再调。没提供的组件省略对应参数。

```sh
python3 scripts/scene.py design coast.scenepack --id coast --name 海岸电台 \
  --art desktop.png --night night.png --zones zones.json \
  --finder window.png --finder-dark window-dark.png \
  --terminal terminal.png --chrome browser.png --palette colors.json
python3 scripts/scene.py check coast.scenepack
python3 scripts/scene.py colors coast.scenepack
python3 scripts/scene.py plan coast.scenepack
```

要直接看素材，在 plan 后加 `--thumbs 新目录`。含桌面的主题会输出 `verified.blockskin` 和预览图。颜色和预览均可在景匣里检查。完成文件校验不代表旧版景匣已经支持新包。

**升级和精简旧包**时保留原件。先看 `colors` 返回的文件体积和视频占比。升级用 `upgrade`，日常分享默认去掉视频，只分享颜色用 `--mode colors`。只生成用户需要的版本。改内部素材、兼容老版景匣或检查分发清单时读[文件格式](references/format.md)。

```sh
python3 scripts/scene.py upgrade old.scenepack updated.scenepack
python3 scripts/scene.py share updated.scenepack light.scenepack
python3 scripts/scene.py share updated.scenepack colors.scenepack --mode colors
```

原片、现场录制、锁屏、开门和授权按[登录画面与实测](references/login.md)处理。分清开机验证、锁屏、空闲屏保和解锁后的转场。只需要其中一项时，其他设置保持原样。

## 应用、验收和关闭

- 预览后说明文件路径、大小、包含的组件、需要手动确认的步骤。按实际证据区分「通过检查」「文件已生成」「应用已加载」和「实机看到效果」。分享前核对使用范围、署名和私人信息。另存只会写本地文件。
- 只收藏用 `library add 文件.scenepack`。需要启用时按[本机操作](references/applications.md#切换和关闭)明确组件与目标。日常从首页点封面调整，点「启用」沿用上次选择。
- 「先关掉」「恢复原样」优先用首页「恢复原貌」或 `off --dry-run` 核对后执行 `off`。检查每项结果，保留应用、主题、视频和编辑。只有用户明确要清理或卸载时才使用 `uninstall`。手动在其他软件导入的配色要在该软件里切回。
