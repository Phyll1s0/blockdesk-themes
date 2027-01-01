# Native Explorer · 游戏式场景导航

景匣的 Linux 独立 Sway 会话现在提供与 Mac 1.10/1.11 同一种交互语言：开阔场景、物件入口、图鉴、轮盘、地图和菜单。这是 **真正的 GTK 客户端、Wayland 合成器和本机应用打开过程**，而不是 HTML 演示。无需根据主题写新程序；引擎读取已校验的 v1–v4 热区、四时段图像与 launcher 角色，以同一套可信操作实现。

## 一次导入

安装 [ECOSYSTEM.md](ECOSYSTEM.md) 所列的 Python、Pillow、GTK3（含 python3-gi-cairo）和 Sway 依赖后，从普通用户图形会话运行：

```sh
git clone --branch linux-unified-world --single-branch https://github.com/Phyll1s0/scene-pack.git
cd scene-pack
python3 -B examples/explorer/build_example.py /tmp/paper-garden-explorer.scenepack
./linux/scenepack import /tmp/paper-garden-explorer.scenepack
# 老包也能明确选择探索模式：
./linux/scenepack import examples/original-worlds/garden/garden-v4.scenepack --explore --session /tmp/garden-world
```

有 Mac 1.9 v4 `setup: {mode: workspace, start: scene|inventory}` 的包默认以建议的探索首屏打开；该字段只表示界面建议，不授予修改真实主机的权限。没有此建议的旧包保持原默认热键栏，可以加 `--explore`。v5 声明式布局使用作者定义的边缘与窗体，不可被这一预设覆盖；带必需 dock 的包也不替换它。全流程保留此前的 v3、v4、v5、导入与撤销路径。

| 在探索窗口内 | 操作 |
|---|---|
| B | 本机应用图鉴、分类、搜索、四种排序、分页 40 项、详细信息；单击选择，Enter/明确打开才启动 |
| Tab | 8 位轮盘；方向键、悬停只选中，明确点选/Enter 打开或给空位赋值 |
| M | 完整场景图与实际热区索引；有作者 `launcher.map` 则单独显示分时导览图，不把不同构图的坐标硬贴到地图 |
| Esc | 从子界面回到场景；场景打开世界菜单 |
| H | 隐藏/显示场景 HUD 及热点 |
| 右侧四格 | 使用本机前四快捷位；空位进入图鉴明确赋值 |
| Super+B / Super+Tab / Super+M / Super+E | 已在普通应用内时，打开对应入口或回到场景 |
| Super+Shift+E | 退出独立会话，回到原系统 |

图鉴使用真实 Gio DesktopAppInfo，跳过要求外层 D-Bus 或终端激活的条目。应用名单/快捷位不在主题包里，作者不能指定可执行文件或自动运行命令。选择空位后进入图鉴，搜索、排序和选择不改变原有格子；明确 Assign 才保存，替换同一应用会交换位。默认快捷位留在私有会话；若希望关闭后再回来仍记得，显式选择一个已有的、你拥有且权限为 0700 的目录：

```sh
mkdir -m 700 ~/scenepack-local
./linux/scenepack import /tmp/paper-garden-explorer.scenepack --preferences-dir ~/scenepack-local
```

只在你实际修改快捷位时写该目录下按主题 id 区分的 JSON。不会把本机 app ID、目录、授权放入可分享文件。

## 麦灯谷物品栏与连贯互动世界

麦灯谷的 `launcher.style` 使用 `bottom + pixel + pixel` 组合。Linux 采用底部八位本地快捷位与第九格 Applications，原图、热点、四时段菜单近景和地图从同一 v4 包读取。1–8 使用快捷位，右键更换，E/B/9 进入应用图鉴。其他样式保留旧侧栏。Mac 特有的频道/仓库/segments/tuner 继续安全验证与保留，在 Linux 上使用普通原生控件，不会执行主题提供的代码。

当没有 v5 专属布局，`import v6.scenepack --play` 会让 Garden 与 Explorer 共用同一个 Sway 合成器：背景始终保留植物与鱼的真实状态，底部 Apps / Quick ring / Garden / Menu 控件打开可信应用图鉴、轮盘或菜单。图鉴由正常 GTK 窗口实现；后台游戏不拦截其他应用点击和普通键盘输入。从庭院启动应用时工作区 2 负责实际工作。关闭新启动的最后一个工作窗口可自动回到庭院，仅当仍在该工作区时自动发生；`Super+E` 显式返回庭院，应用仍可在工作区 2 继续使用。主动切换其他工作区后不抢焦点。带 v5 专属布局的 v6 包仍保留其声明式 shell。

## 原生边界

场景是私有会话里无边框全屏 GTK 普通客户端（只覆盖私有会话，不覆盖外层系统），应用实际打开后隐藏；当所有普通窗口关闭且还在原工作区时自动回场景。切去其他工作区不会强行打断；任何时刻可用 Super+E 手动回来。该行为不接管宿主桌面、生产登录、真实锁屏、PAM、系统 Dock 或应用内部。仍需在有真实图形会话的机器验证宿主快捷键、跨屏、高 DPI 与第三方应用的可用性。

主题资源全经原 SkinPack 验证器校验；explore 仅复制固定类型 PNG 资产，从受限角色及颜色派生 CSS，不执行主题代码。未识别的热区不执行命令。箱子/文件夹、船/罗盘、书本等已知入口使用实际本机已安装、可安全打开的默认程序；不存在合适默认项则显示对应类别图鉴由你选择。已实现的 launcher 视觉属性是样式颜色、边角、有限字体/尺寸和分时背景、头像、图表；不是任意 CSS 或任意布置（v5 负责自由结构）。

原生验证：`tests/explore_native_smoke.py` 使用真实 Sway、GTK、Wayland virtual keyboard 与 Foot。测试检查明确赋值与打开、独立应用输入不被拦截、归来、昼夜、地图、菜单、无宿主配置变化，并对实际截图与场景背景的像素匹配及图鉴/轮盘实际分配尺寸进行额外校验。旧 v3/v4 及 v5 两种布局仍由同一 CI 验证。
