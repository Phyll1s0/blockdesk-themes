# 从一套色板适配常用软件

## 先决定改到哪一步

| 用户希望的效果 | 景匣负责 | 还要做什么 |
| --- | --- | --- |
| 各种小软件、微信、QQ、飞书有统一风格 | 选 focus，在普通前台窗口外侧加主题色描边 | 需运行景匣桌面。不会改聊天气泡。全屏、窗口贴边、低电量、锁屏时隐藏 |
| VS Code 及同类编辑器 | vscode、cursor、codium、windsurf、antigravity 共用颜色映射，在默认用户 settings.json 添加一段可撤销的配色 | 分别指定目标。编辑器已自定义的颜色优先。选择浅色或深色后应用，必要时重载窗口 |
| Codex 桌面端 | `codex` 生成两套外观文本。可在景匣「应用连接」主动开启跟随 | 通过外观设置的复制和导入按钮读回核对。首次需允许景匣控制应用。按钮或格式不匹配时，可手动复制导入。保留字体，手动修改过的配色需重新核对 |
| Google 搜索网页版 | `google` 让扩展在本机读色板，为首页和结果页搜索栏换色。新标签页优先用主题包里的 Chrome 专图，缺省时再跟随桌面时段 | 首次在 Chrome 启用开发者模式，加载一次固定目录。选择新标签页时，Chrome 还可能要求确认保留更改。停用旧版同类组件，避免两个扩展同时改一页 |
| Slack | 用 `codes` 生成浅色和深色的四色值 | 在 Slack 的外观设置里应用。手动导入前先保存原配色 |
| iTerm2、Typora、Zed、Ghostty | iterm、typora、zed、ghostty 写入两套独立主题文件 | 在软件内选用 ScenePack Light 或 Dark。Ghostty 可选 light:ScenePack Light,dark:ScenePack Dark |
| Obsidian | obsidian 导出日夜 CSS 片段 | 在应用配色结果点「显示文件」，复制到需要的库的 .obsidian/snippets 并启用 |
| 支持变量的其他工具 | common 生成 colors.json 和支持 prefers-color-scheme 的 colors.css | 在工具内引用所需文件。不能直接读取这些文件的应用不会自动换肤 |

在景匣的「应用配色」点「常用」看通用、VS Code、Codex 和 Slack。点「本机应用」看检测到的可选项。应用列表只查固定位置，非标准安装位置可能检测不到。代码和聊天外观的预览是示意。剪贴板、导出的文件、第三方软件显示的效果分别验收。

## 怎么确认真的跟上了

- VS Code 要看实际窗口和用户配置中景匣管理的颜色。工作区覆盖值和用户自定义颜色留给用户。检查两个主题往返后，原来的自定义值是否仍在。
- Codex 首次在「应用连接」主动允许跟随。安装版景匣中切换，以及本机安装的命令行切换，都能在应用后核对外观。命令行结果里 `codexStatus=verified` 才表示两套颜色都已核对，`restored` 表示已恢复。重复点同一套时，`unchanged` 表示本次没有改动，沿用上次核对记录，没再打开外观设置。出现 `attention` 就看 `codexWarning`，保留备份。只有导出文件时请说明尚未导入。在别的机器上导入主题不会继承这个授权。
- 给新标签页留一张独立横图，建议左侧留出标题和搜索框的位置。打包时用 `--chrome` 指定一至三张 PNG，同时带 `--apps` 配色。用景匣收藏并启用 Google 配色，或在命令行应用时加 `--remember`。无需用户逐套重装固定扩展。
- Google 先到「应用连接」检查版本和启用状态。装了旧主题的「景匣 · Google 外观」或「景匣 · 新标签页」时，只停用对应的重复项。保留用户的 Chrome 标签栏主题。切换后分别看 Google 首页、搜索结果的搜索栏和已打开的新标签页。新标签页不显示景匣字标。Chrome 自己的标签栏和地址栏不受网页配色控制。
- 如果应用仍显示旧颜色，先确认目标已选、连接已启用，核对应用自身的颜色设置。只在更新扩展代码或首次加载时重新加载扩展。换色时无需重复安装。

## 配色文件

打包器读取 apps/palette.json，最多 16 KiB。浅色和深色都需要底色 base、面板 surface、强调色 accent、信号色 signal 和文字 ink。用途差异只写变化的颜色。白天的阅读区可偏暖，夜间的代码区可降低饱和度。正文与底色、面板的对比度分别至少 4.5。看一下强调色和选中行，避免光标、链接和提示混在背景里。

```json
{
  "format": "scene.colors/1",
  "light": {"base":"#F3F8F7","surface":"#DEEBE7","accent":"#006861","signal":"#9C4617","ink":"#19323E"},
  "dark":  {"base":"#091526","surface":"#15273B","accent":"#71E9D3","signal":"#FFB46D","ink":"#E2F4FF"},
  "overrides": {
    "editor": {"dark":{"base":"#0B1928"}},
    "terminal": {"light":{"ink":"#142A42"}},
    "reading": {"light":{"base":"#FBF5E9","ink":"#352D28"}}
  }
}
```

只接受[配色结构](palette.schema.json)中的字段。配色文件没有软件列表、私有路径、代码、账户设置或下载地址。源图只用于取色时，色板中不会携带原图。

## 切换和关闭

**桌面和已接入的配色一起换，锁屏、登录和开门不动**。先核对预览。确认 `rows` 全部可用、`restore.complete` 为真，且收起范围和 `targets` 符合用户的要求。替换 DIGEST 为本次预览的 `digest`。应用后把返回的 `saved` 用作 THEME_KEY。再次切换前用 `library list` 查该主题的 `updated`，用它替换 REVISION。

```sh
python3 scripts/scene.py wear coast.scenepack --dry-run
python3 scripts/scene.py wear coast.scenepack --expect DIGEST
python3 scripts/scene.py library list
python3 scripts/scene.py switch THEME_KEY --revision REVISION --dry-run
python3 scripts/scene.py switch THEME_KEY --revision REVISION
python3 scripts/scene.py off --workspace --dry-run
```

`wear` 默认联动桌面、上下栏、访达窗口背景、终端和仍受管的应用配色。新包没带的旧访达背景、终端和应用配色会收起。同一桌面下已失效的受管图层也会清理。只对选择过的本机适配生效。先检查手动改动，再写入，遇到冲突保留并报告。只想改一部分，使用下面的 `apply --only`。需要恢复锁屏和开门时才考虑「含系统还原」或「恢复原貌」。

**只改一项或完整关闭**

从 Skill 目录运行。VS Code 可以用 `--targets vscode`，配色跟随可用 `--targets codex google`。命令行只准备本地配色文件。首次使用请在景匣「应用连接」里完成设置。Slack 只提供配色文本。下例演示了不同操作，按用户要求选用。plan 不写入应用设置。应用时传入预览返回的摘要替换 DIGEST。只要配色就只选 apps。要开启描边还要确保桌面正在运行。不要为了看效果擅自启动桌面或隐藏 Dock。

```sh
python3 scripts/scene.py apps
python3 scripts/scene.py codes colors.json
python3 scripts/scene.py plan coast.scenepack --only apps --targets vscode common --look dark
python3 scripts/scene.py apply coast.scenepack --expect DIGEST --remember --only apps --targets vscode common --look dark
python3 scripts/scene.py library list
python3 scripts/scene.py switch THEME_KEY --dry-run
python3 scripts/scene.py switch THEME_KEY
python3 scripts/scene.py off --dry-run
python3 scripts/scene.py off
```

- 默认只改所选。整套切换加 --replace 并选择 desktop。新选择应用成功后，停用没选的景匣访达背景、终端、应用配色、包内解锁动画和动态系统墙纸。浏览器内的开关和手动导入的主题仍归各应用管理。
- 如果用户只想回到上一批，先查 history，再 undo 对应记录。off 会检查登录项、解锁动画、桌面与 Dock、访达、文件图标与标签、终端、应用配色、系统墙纸和独立屏保。off 不会重置锁屏姓名、认证、屏保计时或删除主题。遇到 attention 要报告哪一项保留了，避免清理恢复资料。
- VS Code 配色仅写入带边界标记的颜色块。重复切换时保留外部编辑。不要自行重写整个配置。编辑器和终端须另开窗口检查。通用文件输出到 ~/Library/Application Support/Blockdesk Workshop/AppColors。恢复时移除景匣生成且未经修改的派生文件，用户复制出去的文件保留。
- Codex 导入文本和 Slack 的四色值由 codes 命令从配色生成。原软件若不接受，不修改内部数据库、不注入脚本、不关闭签名保护。在软件设置中按色值手动选色，说明版本限制。
