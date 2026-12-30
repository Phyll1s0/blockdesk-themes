# SkinPack v4 — 可扩展视觉世界数据格式

v1–v3 的九类内容、复用 PNG、日夜色板及视频继续原样保留。v4 在其上承载
**跨平台语义组件、几何、动效意图、原生风格与昼夜变体**。它不是可执行主题、
脚本压缩包或自动获取系统权限的安装器。

一个 v4 `.scenepack` ZIP 的所有成员仅为：

- `manifest.json`，上限 64 KiB；
- `base.scenepack`：**一份现有的 v1/v2/v3 主题包，字节原样保留并重新完整校验**；
- 至多 64 个引用中的 `assets/<slug>.png`，单个 8 MiB、合计 32 MiB。
  PNG 为静态 16–4096 px 宽高、最多 800 万像素、8 位或以下色深，像素流按实际
  IHDR 解压上限验证。无 APNG、SVG、压缩文字或 ICC 数据。

包内不含代码、执行命令、配置脚本、远程 URL、字体程序、账号、认证信息、任意文件路径、嵌套 v4 包。
新资源全部以清单的长度和 SHA-256 校验；与旧 pack 的 PNG aliases 不同，
v4 的多个组件/变体直接复用同一资源路径，不另设别名。禁止未引用成员。
ZIP 必须是确定性未压缩 ZIP32，拒绝重复名称、特殊文件、符号链接、路径穿越、
额外数据、加密和压缩条目（内层 legacy 仍遵循旧读包规则）。

## 最小输入

```json
{
  "format": "scene.pack/4",
  "id": "my-native-world",
  "name": "My Native World",
  "version": "1.0.0",
  "base": "base.scenepack",
  "components": {
    "dock": {
      "required": false,
      "style": {
        "shape": "pixel",
        "size": 72,
        "border": 3,
        "spacing": 8,
        "colors": {"background": "surface", "foreground": "ink", "border": "accent"}
      },
      "assets": {"frame": "assets/dock-day.png"},
      "variants": {
        "night": {
          "style": {"colors": {"border": "signal"}},
          "assets": {"frame": "assets/dock-night.png"}
        }
      }
    },
    "notification": {
      "style": {"shape": "rounded", "radius": 8, "motion": "subtle"}
    }
  }
}
```

构建时不填 `files`；生成器添加完整资源记录
`"files":{"base.scenepack":{"bytes":123,"sha256":"..."},...}`。
可选 `author` / `license` 为短文本。
ID 为字母开头的小写连字符 slug（最多 48 字符），version 为三段数字。
包标识可独立于 legacy 的 ID；兼容导出报告会给出真实内层标识。
`required` 缺省 false；**应用器必须拒绝声称已完整应用未实现的 required 组件**，
不能以字段通过 parser 校验冒充能力可用。

### 组件注册表

| 注册 ID | 语义范围 |
|---|---|
| desktop | 桌面/壁纸视图、动效意图 |
| panel / dock | 顶栏与快捷物品栏 |
| launcher / notification / control-center | 应用目录、系统通知、设置与控制 |
| window / toolkit | 原生窗口与工具包控件语义 |
| file-manager / terminal / app-icons | 文件界面、终端风格与图标 |
| greeter / lock / boot / entry | 各自独立的登录界面、会话锁屏、开机动画、认证后进入世界的视觉意图 |

这些是 **数据 schema 的注册 ID，不是兼容性承诺**。尤其 greeter/lock/boot 只是可描述组件；
只有目标环境的可信适配器有能力才可实施，认证/安全界面保留独立授权。
新的组件 ID 需由引擎扩展注册，不接受导入包自行定义的未知代码。

### 通用 style / assets

每组件都支持下列按需字段，具体意义由平台能力表兑现：

| style 键 | 值 |
|---|---|
| shape | rectangle / rounded / pixel |
| radius | 0–40 整数 |
| border | 0–8 整数 |
| spacing | 0–48 整数 |
| size | 16–128 整数 |
| opacity | 0.2–1 有限数值 |
| font | system / mono / serif / pixel（抽象风格，不带可执行字体） |
| motion | none / subtle / full（不允许用户任意 shader 或代码） |
| layout | top / bottom / left / right / center / grid / stack |
| colors | background / foreground / border / accent / indicator → base / surface / ink / accent / signal 或 #RRGGBB |

几何字段为逻辑像素意图，不直接注入 shell 命令；平台需按实际可用语义做降级并报告。
colors 默认引用 legacy 授权色板的语义值；显式色值也是 data，不会注入 CSS。
适配器必须检查其可读性和安全性（尤其前景/背景对比度），不得把任意数据当 CSS 拼接执行。

assets 可指定 background、frame、icon、overlay、thumbnail 中的任意一个；
只接受上述合法 asset 路径。一个资源可被多处引用。variants 的键为 dawn/day/dusk/night；
只允许 style 与 assets，按字段覆盖。colors 按各色槽合并，保留未覆盖的角色。
`resolve_component(manifest,id,phase)` 返回完整的 required/style/assets；缺失组件返回 None。
必须先 validate/read 才可使用。

`phases` 是可选完整时间表：四个键都要提供，值为按顺序严格递增的本地 HH:MM。
默认 dawn 05:30、day 08:00、dusk 17:00、night 20:00。夜间跨越午夜。
`phase_schedule()` 和 `phase_at()` 可供宿主决定实际执行能力；并不修改系统时间。
legacy 原有的日/夜媒体仍附在 base 里，v4 PNG 资源可单独表达四相位视觉。

## 创作、校验、兼容导出

从仓库根目录：

```sh
# 生成真实 v4 样例，留出独立目录
python3 -I -B examples/skinpack-v4/build_example.py /tmp/wayfarer-v4.scenepack
python3 -I -B pack/skinpack_v4.py identify /tmp/wayfarer-v4.scenepack
python3 -I -B pack/skinpack_v4.py validate /tmp/wayfarer-v4.scenepack
python3 -I -B pack/skinpack_v4.py project /tmp/wayfarer-v4.scenepack /tmp/wayfarer-v3.scenepack
# 自己创作：源目录下包含 base.scenepack 及引用的 assets/*.png
python3 -I -B pack/skinpack_v4.py build manifest.json source-directory new-theme.scenepack
```

旧 macOS 1.7 仅承诺 v1–v3，**不能直接读取 v4**。上面的 project 会保留并验证内层包身份和
每个字节，同时明确列出被丢弃的组件、资源、required 组件与自定义时间表。
转换结果不是完整 v4 体验，不能自动假设用户接受降级。源包不改变，不覆盖已有目标。
本地 schema 验证经 Linux Python 测试；本阶段没有在 Mac 1.7 实机验证升级后的 v4 导入。

[原创完整样例](../examples/skinpack-v4/Blockwild-Wayfarer-v4.scenepack) 包含全 15 类语义组件，
视觉来源仍为原本原创 Wayfarer v3，新增边框与罗盘像素素材由
[可复现构建器](../examples/skinpack-v4/build_example.py) 生成，不使用第三方游戏资产。
哪些组件真正被实际引擎支持必须看对应适配器能力与运行测试。

```sh
python3 -B -m unittest discover -s tests -p test_skinpack_v4.py -v
```
