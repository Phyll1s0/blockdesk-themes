# 只拿一份 Skill，能做出能点的主题吗？

可以。现在拿到独立的 `scene-pack.zip`，在有 Xcode 命令行工具的 Mac 上，就能制作、查包、调热点、看菜单和试用侧栏。出图和试用都不需要先启用主题。

[从可编辑样例开始](../skills/scene-pack/references/first-world.md) · [麦灯谷源码和成品](../examples/lantern-valley/) · [复测脚本](../tests/scene_preview.sh)

## 两次试做

两轮均使用独立的 6.3 Astra 会话。交付要求相同，做一套原创方块场景，保留 Mac 应用图标，覆盖四个时段，让画面上的物件能点，保留电脑原状。两轮的创作题材不同，工具也随之修订。这里记录能否完成步骤和实际出错的地方，不能据此计算提效百分比。

| 验收 | 第一轮 · 麦灯谷初稿 | 第二轮 · 松湖星台 |
| --- | --- | --- |
| 能拿到什么 | 当时安装的 Skill 副本 | 只给新版压缩包，未提供项目源码 |
| 制作 | 先建底包，再手写外层清单和素材路径 | 从 `init --world` 换图，用 `make` 一次生成 |
| 看到的画面 | 作者另写程序拼预览。后续用宿主复核，仍是通用网格和侧边菜单 | 直接得到 14 张原生合成图和签名的试用窗口，能检查背包、地图和菜单 |
| 发现的问题 | 热点输出目录要预先建好，Esc 与 B 的文档互相冲突，`partial` 无法判断具体字段 | 动效关闭仍要填有效数值。主页和图鉴出现相同图案。作者另写脚本核对了 18 个按钮位置 |
| 交付后的修订 | 加入新建目录、字段级回退说明、原生预览和可选试用窗口 | 加入七文件起点、具体范围提示、相同按钮检查、离线拖框和常用栏放大图 |

公开的麦灯谷经过第二次设计，包含菜单近景和重新排过的控件。两轮原始试做、诊断记录和本地主题留在各自的工作目录。仓库只附可重建的公开样例。

## 哪些判断需要看图

以前图案在压缩包里，检查就能通过。但按钮可能落在旁边的树上，地图可能裁掉灯，用户打开菜单也可能看到另一套视觉风格。

![可在原图上校准的热点编辑器](creator/hotspots.webp)

- **看得见**。四张场景共用物件坐标，另看宽屏、窄屏。检查 `hiddenHotspots`、`views.json` 中的实际按钮范围，以及按钮是否落在正确的物件上。
- **能操作**。在麦灯谷试 `E`、`B`、`9`、`Tab`，再右键换一个应用。打开示例应用，试常用栏的切换、折叠、展开和返回。
- **知道哪些会变**。`inspect 新包 --against 旧包` 逐项比较验证过的文件记录和配置。比如把璃月原版换成完整版，差别只有新增的 `lock` 与 `entry`。要看此刻的 Mac 会怎样处理，另用 `plan`。不要把含本机信息的结果塞回分享包。
- **知道哪些尚未测**。试用不会实际接管桌面、启动真实应用、写 Chrome 配置或修改锁屏。真实授权、系统顶栏的透明度和多显示器显示仍需在目标 Mac 复核。正式版 1.10.3 用常规图鉴打开新的 v4 主题。

## 复测

在仓库根目录运行。默认测试从头打包并解压一份独立 Skill。也可以把已有的 `scene-pack.zip` 作为脚本参数。

```sh
bash tests/scene_preview.sh
```

同时有 Google Chrome 和可由 Node 加载的 `playwright-core` 时，可继续检查浏览器中的拖框、按键和导出。

```sh
SCENEPACK_EDITOR_TEST=1 bash tests/scene_preview.sh
```

测试用的是临时用户目录和固定的示例软件。它在 6 个画面里检查 5 个物件，导出调整后的坐标，重新打包，再核对实际按钮的移动。要检查文件名、引用、隐藏项、目录保护、重复图案和证据清单，见 [Skill 命令测试](../tests/scene_skill.py)。

## 参考了哪些实现

| 实际问题 | 参考 | 落地方式 |
| --- | --- | --- |
| 能读说明，能否做出成品 | [Agent Skills 参考校验器](https://github.com/agentskills/agentskills/blob/83021e2be457a9b6679148719c1f6074f0ad975e/skills-ref/src/skills_ref/validator.py#L150-L185)、[agent-skills 的分层评测](https://github.com/addyosmani/agent-skills/blob/abeb209c43eb9fff62ab078d48c16d8d11d6257c/evals/README.md#L18-L21)、[SkillEvaluator](https://github.com/NVIDIA/SkillEvaluator/blob/fc01d5fd1799aba19684f8038c77d1f2009c91aa/docs/agent-skill.mdx#L151-L170) | 运行参考校验器检查源码和分发目录，再独立用压缩包做成品。格式校验不能代替操作测试 |
| 图片缩放后怎样调热点 | [BBox Mapper 的框选与导出](https://github.com/AdmiJW/BBox-Mapper/blob/795b81579828fa00e73ebf12881f8ed904ba7592/README.md#L9-L15)、[React Image Crop 的比例坐标](https://github.com/dominictobias/react-image-crop/blob/57fd3429e148e286db59af2f0805caa6ff6940d6/README.md#L96-L109) | 同时记录原图比例、裁切后的底图和真实按钮。导出只保留原图比例和动作。使用浏览器内置功能，无网络依赖 |
| 切应用时不要每次重建一排按钮 | [DockDoor 的变更合并](https://github.com/ejbills/DockDoor/blob/68e8202ffbb446b5bf2d0baa848c41988566a7b5/DockDoor/Utilities/Window%20Management/SpaceWindowCacheManager.swift#L23-L62) | 常用栏数量不变时复用按钮。只更新图标、状态和无障碍标签。检查切换后按钮对象仍在 |
| 不同屏幕和版本如何退回 | [ES-DE 的长宽比适配](https://github.com/RetroDECK/ES-DE/blob/8cb4a95e5fb5b1878ad5ae327f72519cbe4487dc/THEMES.md#L974-L983)、[Obsidian 的兼容版本](https://github.com/obsidianmd/obsidian-developer-docs/blob/cf4de82a8744f4105f93f00e007988d3b1de2e53/en/Reference/Versions.md#L6-L13) | 增加两种裁切检查，保持有效 v4 底包。明确标出老版本看不到的控件 |
| 怎么知道两套主题差在哪 | [chezmoi 的状态对照](https://github.com/twpayne/chezmoi/blob/04a16c163295eb0322cfee564dbc429778b442d0/assets/chezmoi.io/docs/reference/commands/status.md#L6-L10) | 把离线包对照和本机启用计划分开。离线工具不读取个人应用列表 |

参考校验器用于开发验证。普通用户的主题和试用窗口均不包含这些项目的代码或网络服务。
