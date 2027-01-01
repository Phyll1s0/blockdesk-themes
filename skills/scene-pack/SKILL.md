---
name: scene-pack
description: "用景匣 ScenePack 在 macOS 或 Linux 上制作、检查或预览 .scenepack 主题和互动桌面，也可按要求导入、切换或恢复主题。适用于设计分时场景、应用背包、Dock 和上沿、访达与应用配色、锁屏及解锁画面，或改造已有主题包。"
---

# 景匣 ScenePack

先弄清这次要交付什么。只要主题、预览或试用窗口时，完成文件就好。需要改变这台 Mac 时，再核对本次会改哪些项目。沿用用户已经给出的范围，没提到的组件留空。

## 先选入口

从 Skill 目录运行 `python3 scripts/scene.py`。下文的命令用这份脚本，避免旧版命令行缺少功能。Python 需要 3.9 或以上。输出用新路径，保留原包。

在 Windows 上，用 `python scripts/scene.py` 制作和检查静态主题包，参见[PowerShell 示例](references/guide.md#素材清单)。用色号或已有色板配色。主题库、访达和系统外观需要 Mac，`plan` 仅供查看包内组件和预览素材。

- **从零做互动桌面**，先读[四时段样例和离线试用](references/first-world.md)。下面的样例能直接运行。根据需求替换画面、物件位置、配色和界面，检查是否混入样例图案。不要把未改的样例当成用户定制的成品。
- **已有素材或只做几项**，按[素材清单](references/guide.md#素材清单)命名，直接 `make`。普通 `init` 只默认打包一份日夜色板，不需要它就移走 `palette.json`。单个图标、配色或视频也能成包。单独指定路径用[格式与命令](references/format.md)里的 `design` 或 `create`。
- **改已有包**，先 `inspect` 看组件。追加图案、视频或单改一项优先用 `share 原包.scenepack 新包.scenepack --mode full` 加对应参数。要编辑 v4/v5 外层，用 `unpack` 和 `build`，保留底包和未知用途的素材。仅在需要增加配色时用 `upgrade`。
- **实际启用或关闭**，跳到[在本机生效](#在本机生效)。用户想一键关掉效果时用「恢复原貌」，保留应用和收藏。

```sh
python3 scripts/scene.py init 小屋 --world
python3 scripts/scene.py make 小屋 小屋.scenepack
python3 scripts/scene.py check 小屋.scenepack
python3 scripts/scene.py inspect 小屋.scenepack
python3 scripts/scene.py preview 小屋.scenepack 小屋预览 --trial
```

只要四时段背景、热点和原图标，用 `init 小屋 --world --minimal`。普通的 `--world` 还会带应用色板和装饰图。准备交付前用 `inspect 新包.scenepack --against 旧包.scenepack` 分别核对底包、分时图和界面设置。

## 从用户想看到的画面做起

参考一款游戏时，先定平台。看同平台实机里的常驻画面、打开菜单和选中物品的状态，找影响使用的区别。记录来源，分清实机画面、启动器、模组和玩家自绘。只研究实际存在且与需求有关的界面。建造题材通常靠视角、材质、光照和物品格辨认。以人物为主的静态插画才读[选角](references/casting.md)。

选两三个画面中本来就有的物件，让它们对应常用操作。比如点灯换时段、点箱子开访达。用用户提供或可用的素材，按[画面和热点](references/visual.md)在最终底图上定位。清晨和夜晚换光线时保持物件位置不动。菜单、格子、应用图标和状态由景匣绘制，别画进墙纸。

- 要改菜单、图鉴、地图、轮盘或进场，读[界面与兼容范围](references/worlds.md)。场景里按 Esc 打开主菜单，B 看全部应用，Tab 选快捷位。像素物品栏还支持 E。先看 `inspect` 里的实际布局。定制图鉴布局可用 v5，Mac 仅在图鉴内预览，不能据此承诺更改系统窗口。
- 要做主题栏，读[上沿和 Dock](references/artwork.md)。保留 Mac 菜单，优先通过 `bars.json` 的 `"appIcons":"system"` 保留可辨认的应用图标。
- 要配套软件，先做日夜通用色板，再按用户选的应用细调。只在具体目标会改变交付物且没有现成偏好时，简短问一次。读[应用适配](references/applications.md)，区分应用内部配色、桌面栏和图标。浏览器可用独立图片。
- 要改文件或文件夹，读[图标和标签](references/items.md)。要改锁屏、登录或开门，读[两段视频与验证](references/login.md)。锁屏循环和验证后动画分开核对，四时段桌面不会自动生成四段视频。

## 交付前看实际结果

1. 用 `check` 验包，`inspect` 读回组件、热点和兼容状态。检查 `roles` 中的 `blocked`、各时段 `launcher` 的回退项和 `warnings` 里的重复按钮。整包可读、部分字段生效和实际启用是三件事。
2. 有桌面时在 Mac 上用 `preview` 出图，打开生成的图检查裁切、文字和原图标。用 [zones.html](references/first-world.md#校准可点物件) 对照物件和按钮，修正后重新打包验收。要可点窗口再加 `--trial`。无桌面的包用组件自己的检查方式。无法渲染时如实标清已验证的范围。
3. 交付原包、最能说明效果的预览和用户要的可编辑源文件。不要公开个人路径、应用清单、账号、偏好或本地诊断。仅在用户要求发布且素材允许分享时上传。默认另存约 15 秒锁屏原画短片。完整原片用 `--mode full`，经用户选择才用 `--mode lite` 去影片或 `--mode colors` 只留配色。检查静音、首尾和导出体积。

## 在本机生效

- 双击主题，核对「随包启用」后点「一键启用」。缺失的锁屏和开门沿用原状。只换选定项目用「自己选组件」，只保存文件用「只收藏」。需要切换桌面与已接入的应用并保留视频时用「联动换装」。
- 命令行按[应用与切换](references/applications.md#切换和关闭)执行。先 `plan` 或 `wear 文件.scenepack --dry-run` 核对本机目标、权限、手动步骤和待恢复项。实际启用时使用本次摘要和明确选择。文件夹、系统授权、Dock 双向同步、登录与自动展开属于本机选择，不能由主题包决定。遇到系统验证让用户在系统窗口完成。
- 切换测试按 A → B → A 读回，再重复一次当前主题检查是否多写。核对场景物件、菜单、应用和视频。分清用户主动保留的片段和上一套意外残留的片段。真实应用使用各自的读回结果，勿把生成配置等同于已经采用。
- 暂停联动用 `off --workspace`，恢复全部用 `off`，先加 `--dry-run`。仅撤销最近一次用 `history` 和 `undo`。用户明确要求卸载才用 `uninstall`。

## 在 Linux 上应用

在统一 Linux 分支的源码根目录，运行 `./linux/scenepack import 包.scenepack --plan` 核对组件、权限及确定性导入摘要；`./linux/scenepack import 包.scenepack --explore` 启动私有原生探索模式。v4 `setup.workspace` 推荐首屏时独立导入默认采用探索。包内 `interface` 先验证再报告本平台支持范围，Mac 专属渲染与验证后进场效果不等于 Linux 支持。v5 声明式布局走经校验的原生引擎，v6 创作可在 `world.json` 中填写经过校验的 `play` 字段并用正常 `make/check`；只允许可信游戏模块与引用的 PNG 素材。运行游戏仍需要显式 `--play` 或导入器勾选。Linux 安装 Pillow 后普通 `make` 可直接从 PNG 在本地取配色。对宿主应用只用经用户同意、可回退的确定性事务。离线创作可参考[世界创作](references/world-creation.md)。Linux 入口见[原生探索](../../linux/EXPLORER.md)；任何 Linux 原生合成截图均须真实验证。
