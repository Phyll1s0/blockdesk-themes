---
name: scene-pack
description: "创作、预览、校验、导入和恢复景匣 ScenePack 桌面生态主题（.scenepack/.blockskin），适用于用图片或原创风格统一桌面、Dock、窗口、图标和应用色板，以及编辑或分享现有主题。支持 macOS 创作和 Linux 生态实验；不用于普通壁纸搜索或操作系统安装。"
---

# 景匣 ScenePack

目标是一份可独立导入的主题包：图案、空间和交互都应说同一种设计语言。**创作可以使用 AI；导入不能依赖 AI。** 主题只携带数据，可信适配器负责执行。先确认系统和用户要的结果（交付包、预览、启用或恢复），沿用已有素材与偏好。

## 选择路径

- **从风格开始，没有素材：** 可直接用 [离线世界创作器](references/world-creation.md) 生成日夜画面、图标、Dock、Finder、终端、Chrome 和通用色板。先做一套可打开的草案，按视觉需求迭代。无需照片、模型调用或私有安装环境。
- **有素材或希望特别定制：** 按[素材清单](references/guide.md)组织文件。先从同一画面找两三个识别物件，提炼为轮廓、材质、色板、图标语义和动效；不要把按钮文字、系统菜单画在壁纸里。只读所需的[画面与热点](references/visual.md)、[上下栏图案](references/artwork.md)、[应用适配](references/applications.md)、[文件外观](references/items.md)或[视频与认证](references/login.md)。缺素材就保留现状；无需为一个图标创建整套桌面。没有授权分发的素材只留在本地。
- **修改、整理现有包：** 优先使用 `share --mode full` 继承未改内容，另存新文件。仅改应用色板用 `upgrade`；变小可先查看 `share --mode lite` 或 `--mode colors` 的损失，别暗中降低画质或删除组件。[格式和兼容性](references/format.md)。
- **收到包，只想用：** 跳过创作步骤，用系统对应的确定性导入工具。先核对覆盖、冲突、权限和手动步骤；只收藏不等于启用。导入数据时不执行包内代码或命令。旧 v1–v3 与扩展版本的真实支持范围、投影损失须以当前工具检查为准，不假定旧 Mac 读取新格式。

## 制作与验证

源码或已打包的 Skill 中均可运行 `python3 scripts/scene.py`；从 Skill 根目录执行。安装了 CLI 可用 `scenepack` 替代。输出用新路径，保留旧包。

```sh
# 不用 AI 的创作起步：选择 preset 或用 recipe 复现
python3 scripts/create_world.py list
python3 scripts/create_world.py create 海岸来信 --style garden --name '海岸来信'
# 有 v4 注册表时加 --v4，同时保留 v3 兼容包
# 或将自己的素材按 guide 命名，直接进入已有的 v1–v3 编码器
python3 scripts/scene.py make 素材 海岸来信.scenepack
python3 scripts/scene.py check 海岸来信.scenepack
```

- 有夜景时确认同一机位；热点落在真正可见物体上，避免重叠。图标缩到实际大小仍应可区分。正文和背景至少 4.5:1。图片来源、生成参数、未包含或无法启用的组件单独说明。
- 输出文件先做库的 `check`；检查 manifest 和素材摘要，打开实际预览再交付。艺术拼图、运行时原生截图、宿主真正启用是三种不同证据，不混为一谈。
- 用户没指定应用而希望整套主题时，先做通用部分。如果有意义再问一次特定应用偏好，别逐个追问。没有公开适配接口的 App 保留原样，不能为了统一观感注入任意代码或假装修改内部。也不要修改密码、认证逻辑、自动登录或私有用户文件。

## 导入、应用与恢复

**Mac：** `scene.py plan 包.scenepack --thumbs 新预览目录`。只收藏用 `library add`，确认一次本次要启用的支持组件再用「应用所选」或 CLI `apply`（摘要和显式选择见[应用适配](references/applications.md#切换和关闭)）。系统要求的辅助功能、控制其他 App、Chrome 启用等权限由使用者在对应系统窗口授权；现有允许项无需重复申请。仅改上下栏时核对当前 `--bar-target`。对真实文件的外观修改必须另选目录并预览，按[文件外观](references/items.md)；包不存用户文件路径。停止用 `off --dry-run` 与 `off`，退出尚不等于卸载。

**Linux：** 在实际含有 Linux 生态适配器的源码安装中，用 `./linux/scenepack ecosystem plan 包.scenepack` 核对覆盖；`ecosystem launch 包.scenepack 新会话目录` 是不替换原桌面的独立原生体验。`ecosystem prepare` 可生成适配文件，`ecosystem apply-apps` 只对明确选中的真实本地配置使用可回退事务。各发行版、桌面协议和组件能力不同，不能把成功生成导出说成实际启用。详见[世界创作与 Linux 路径](references/world-creation.md)。

只要提供了已检查的主题，用户即可在受支持的安装中预览、勾选、导入和恢复，无需再找 AI 逐个配置。需要权限或不支持的部分，明确说明原因与最少动作，不承诺绕过系统授权。涉及登录/锁屏/引导时只使用受信认证和系统公开接口；预览不改变真实安全界面。
