# 离线世界创作器

`create_world.py` 不是安装器：它把简单想法先做成一个实际 ScenePack，然后交给平台可信适配器。它是可选的创作工具，需要 Python 3.9+ 与 Pillow（用已有环境或独立虚拟环境）。浏览器、Mac、Linux 的导入器本身不需要它或 AI。安装包不包含他人游戏代码、素材、音乐、认证控件或本机权限信息。

## 三种原创视觉设计

| preset | 场景与组件语义 |
|---|---|
| `orbit` | Orbit Observatory：轨道、双环、遥测标记、金属搪瓷圆角图标，终端与工作区偏简洁的技术仪表语言 |
| `garden` | Paper Garden：剪纸山水、月门、芦苇与小灯，圆形徽章、留白、柔和纸色 |
| `atelier` | Brass Atelier：装饰艺术的阶梯拱门、太阳放射纹与彩色玻璃，切角边框、双线黄铜纹、深灰紫与暖金 |

三者不是只换色的模板。每一主题含白天和夜间实际场景、不同结构的 Dock 图层与图标、通用日夜语义色板、文件图标、Finder/终端/Chrome 资源。另有真正生成的清晨、黄昏原图，旧格式只存日夜桌面、可在 Chrome 图库或作者源目录使用其他时相。不会假装打包未生成的视频或真实开机/认证画面。

```sh
# 在 skills/scene-pack（源码或完整发行 Skill）下执行。
python3 scripts/create_world.py list
python3 scripts/create_world.py create /tmp/lunar --style orbit --name '星港夜航' --accent '#258B94' --seed 42
python3 scripts/create_world.py create /tmp/replay --recipe /tmp/lunar/recipe.json
python3 scripts/scene.py check /tmp/lunar/orbit.scenepack
```

也可以在源码根目录使用 `python3 pack/stylegen.py`。输出目录必须是新的；保留已有内容。`recipe.json` 描述 preset、主题名称、种子和强调色；修改它再生成到一个新目录。默认使用本地创作许可标记 `local-only`，确认再分发权后再分享。

输出：

- `assets/`：可直接由 `scene.py make assets 新包.scenepack` 重新编码的原始素材；改动任何一个文件都能独立再打包。
- `recipe.json`：可复现设计的输入，无用户目录或命令。
- `design-tokens.json`：创作者用的角色样式、形状、材质、四时相色板记录。旧包不会擅自读取它。
- `<style>.scenepack`：由正式 v3 打包器构建并独立读取验证。
- `dawn.png`、`dusk.png`：额外原图，保留在作者工作目录；v3 包并未假装拥有可切换的四套原生桌面图。
- `artwork-preview.jpg`：由实际素材文件组成的联系表。检查日夜、热点对应物体、语义配色及图标形状。此图是设计预览，不是系统运行截图。
- `report.json`：包 SHA256、组件、字节数、文字对比度、未包括内容，明确 `installed: false`。

默认生成的是 `scene.pack/3`，能被旧的 Mac 1.7 读取。集成了 v4 注册表的版本可同时生成 `scene.pack/4`：

```sh
python3 scripts/create_world.py create /tmp/atelier --style atelier --v4
# 源码根目录；独立验证或明确投影到旧格式
python3 pack/skinpack_v4.py validate /tmp/atelier/atelier-v4.scenepack
python3 pack/skinpack_v4.py project /tmp/atelier/atelier-v4.scenepack /tmp/compatible.scenepack
```

v4 附加 13 种声明式角色组件：桌面、上栏、Dock、应用启动器、通知、控制中心、窗口、文件管理、终端、应用图标、通用工具包、登录与锁屏静态视觉。四时相原图与每时段样式明确引用，兼容 v3 原件按原字节嵌入。角色样式是设计数据，不代表所有平台已实现渲染；greeter/lock 是预览素材，不含认证逻辑、密码、开机配置、视频或实际安全锁屏。`v4-design.json` 与 `v4-art/` 可编辑，由 `skinpack_v4.py build 清单 源文件目录 新包.scenepack` 重建。无 v4 注册表时不伪造新格式。旧 Mac 1.7 不应直接导入 v4，请使用生成的 v3 或兼容投影并注明损失。

这里的 PNG 与配色仅为起点。作者还可以通过「编辑桌面」、替换独立图层或直接提供自己绘制/生成的素材制作完全不同的视觉世界。导入以真实包内验证过的资源为准，不需要重新推断创意。

## Linux 的一键路径

Linux 生态适配器目前在源码实验分支。应通过平台自己现有的 CLI 加载，而不是在用户机器盲目写 ~/.config：

```sh
./linux/scenepack ecosystem plan /tmp/lunar/orbit.scenepack
./linux/scenepack ecosystem prepare /tmp/lunar/orbit.scenepack /tmp/lunar-prepared
./linux/scenepack ecosystem launch /tmp/lunar/orbit.scenepack /tmp/lunar-session
```

`plan` 给出 supported/导出/手动/缺失等实际覆盖。`launch` 为已配置依赖且允许的 Sway/Wayland 独立会话；退出回原桌面。`prepare` 只是生成文件。主机应用走明确选择、计划摘要及事务撤销，缺少权限的特性保留未应用。旧 Mac 单独用兼容包和 Mac 导入器。

不要安装主题包提供的任何命令，不自动重启应用、不将权限存进分享包、不改系统认证。预览与文件覆盖验证不替代真实 Wayland/现场宿主验证。涉及特定应用前先确认适配器版本和冲突。
