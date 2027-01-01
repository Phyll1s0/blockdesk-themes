# 麦灯谷

一张可以点的方块风景。点河边的灯换时段，点门打开菜单，点箱子打开访达，点日月看时钟，点河面打开浏览器。在试用窗口里，应用都会用示例代替。

[下载主题包](https://raw.githubusercontent.com/Phyll1s0/scene-pack/feat/mac-scene-workbench/examples/lantern-valley/Lantern-Valley.scenepack) · [试用窗口](../../demo/channel/#在-mac-上试操作) · [从自己的图片开始](../../skills/scene-pack/references/first-world.md)

![麦灯谷](../../docs/creator/dusk-scene.webp)

## 先试操作

在仓库根目录运行下面两行。试用只需要 macOS 14 及以上、Python 3.9 及以上和 Xcode 命令行工具。生成的应用在本机签名，未做 Apple 公证。

```sh
bash demo/channel/try.sh "$HOME/麦灯谷试用.app" examples/lantern-valley/Lantern-Valley.scenepack
open "$HOME/麦灯谷试用.app"
```

| 想做什么 | 在场景里 |
| --- | --- |
| 打开主菜单 | 点门或按 `Esc`，再按收起 |
| 看应用 | 按 `E`、`B` 或 `9`。背包每页 27 个应用，`⌘F` 搜索 |
| 使用快捷栏 | 数字 `1` 到 `8`，点空格添加，右键换应用。第九格是背包入口 |
| 看轮盘或地图 | `Tab` 或 `M` |
| 试右侧栏 | 点一个应用或按 `⌘R`，点栏顶部的返回按钮或按 `Esc` 回来 |

**包含范围**　v4 底包有桌面、上下栏和日夜应用配色。外层加了四时段、菜单近景和地图。清晨 05:30，白天 08:00，黄昏 17:30，夜晚 20:00，均为本地时间。没有锁屏、解锁视频、文件图标或自动启动项。用「随包启用」时，已有锁屏和解锁影片会保留。

**兼容范围**　这个分支把 `bottom` 布局、`pixel` 外形和 `pixel` 字体组合映射为物品栏。1.10.3 仍可读取同一个包，沿用通用图鉴。界面控件始终由 Mac 绘制。画面、纹理、图案和地图来自这里的源文件。应用图标由 Mac 就地提供。

## 重新画一份

```sh
python3 -B examples/lantern-valley/build.py ./valley-out
python3 -IB skills/scene-pack/scripts/scene.py preview ./valley-out/Lantern-Valley.scenepack ./proof --trial
open ./proof/zones.html
```

[场景渲染器](valley.cpp)用透视投影画房屋、树林、农田、水面和光照，分别绘制普通视角和靠近房屋的菜单视角。[构建脚本](build.py)调用[PNG 编码器](bitmap.py)和 Skill，保留 `valley-out/assets/` 供修改。主画面输出 2880 × 1800，像素风采用整数倍放大。日夜底图在底包里只放一次。

移动了场景里的物件后，用热点编辑页修正位置。把导出的 `zones.json` 放回素材目录，用下面两行另存，再用 `preview` 复测。

```sh
python3 -IB skills/scene-pack/scripts/scene.py make ./valley-out/assets ./my-valley.scenepack --name 我的山谷
python3 -IB skills/scene-pack/scripts/scene.py inspect ./my-valley.scenepack --against ./valley-out/Lantern-Valley.scenepack
```

在构建命令末尾加 `--starter` 可以重新生成随 Skill 分发的小图样例。它只输出素材，色板由 `init` 按用户选的强调色生成。

交互研究参考了 [Minecraft 官方键鼠操作](https://www.minecraft.net/en-us/article/minecraft-controls)、[物品栏](https://minecraft.wiki/w/Inventory)、[暂停菜单](https://minecraft.wiki/w/Game_Menu)和[村落实机画面](https://yuzukaki1000.jp/entry/2025/08/14/000410)。麦灯谷是独立创作的桌面主题，未使用游戏文件、商标图案、角色或音频。

## Linux 独立会话

同一个包也可从 `linux-unified-world` 分支直接导入，不需要转换为另一套资源。Linux Sway/GTK 根据 `bottom + pixel + pixel` 渲染原生八位快捷栏和第九个图鉴入口。使用 Linux 实际安装的应用和相同四时段图像，Mac 专属的主机连接仍只在 Mac 使用。

```sh
./linux/scenepack import examples/lantern-valley/Lantern-Valley.scenepack --plan
./linux/scenepack import examples/lantern-valley/Lantern-Valley.scenepack
```

依赖和权限见 [Linux 使用说明](../../linux/README.md)。不用启动 v6 游戏；麦灯谷当前是 v4 主题。
