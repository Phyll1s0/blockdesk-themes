# 景匣 Linux · 通用应用适配器

同一套主题不只是一张壁纸。场景中的五个语义颜色（base 底色、surface 面板、ink 文字、accent 点缀、signal 提示），配上派生 ANSI 16 色，可以映射到各应用真实公开的主题接口。统一配色，不统一替换程序。此分支使用 Linux 原生配置机制，不注入应用、不修改可执行文件、不接触认证。

**试用：** [控制中心离线 Demo](../tests/fixtures/Tidal-Radio-Control-Center.html)，下载 raw HTML 再打开。它的昼夜、搜索、映射下载和计划 UI 可以交互；其中的原始 8 份合成配置由实际 CLI 引擎在隔离目录里分别执行了明暗两套事务及读回、恢复。浏览器只展示结果，**不会修改你的电脑**。

## 1. 使用实际应用

```sh
./linux/scenepack apps discover
./linux/scenepack apps registry
./linux/scenepack demo Tidal-Radio.scenepack
./linux/scenepack palette Tidal-Radio.scenepack palette.json
./linux/scenepack apps plan palette.json --look dark --only kitty alacritty vscode
```

根据 discovery 选择你真实装有/配置过的应用。检测只读取桌面项的名称与类型、PATH 中的固定二进制名称和候选配置的存在/所有权；**不执行 Exec，不读取所有应用的配置内容，也不声称它运行兼容**。无配置、多个候选、符号链接或共享文件会阻止适配。可选 `--target vscode=Code/User/settings.json` 只允许已列出的路径。

`plan` 不写配置，显示每项颜色的变化、文件摘要和适配器摘要；不展示字体、快捷键、API token 等其它设置。使用准确的 SHA256 摘要授权对应的写入（以下为占位符，不是实际摘要）：

```sh
./linux/scenepack apps apply palette.json --look dark --only kitty alacritty vscode --expect '<plan.digest>' --dry-run
./linux/scenepack apps apply palette.json --look dark --only kitty alacritty vscode --expect '<plan.digest>'
./linux/scenepack apps history
./linux/scenepack apps verify '<returned transaction id>'
./linux/scenepack apps undo '<returned transaction id>' --dry-run
./linux/scenepack apps undo '<returned transaction id>'
```

修改后按应用自己的方式 reload/restart；读回只证明本地文件的结果，不是 GUI 或实际启动成功。建议先关闭应用及编辑配置的其他程序，以免自动保存并发覆盖。切换明暗配色需分别预览、应用。多个主题事务按最新优先撤销；如果修改后的文件又有其它改动，严格撤销不会覆盖它。可以先预览：

```sh
./linux/scenepack apps undo '<transaction id>' --preserve-unrelated --dry-run
./linux/scenepack apps undo '<transaction id>' --preserve-unrelated
```

仅当受管颜色仍与应用时相同，这才会恢复原色，保留后来独立改动的字体/其它字段。若手动改了同一颜色、结构冲突或权限异常，停止而不覆盖。无法保证与不合作进程的最终原子竞争安全；没有跨应用全局原子 API。

可在本地生成真实只读控制台：

```sh
./linux/scenepack apps dashboard Tidal-Radio.scenepack --look dark --only kitty vscode --output local-preview.html
```

该文件包含你明确选择的本机配置路径、发现的应用名和配色字段摘要。**不要未经检查就公开分享本地控制台或恢复日志。** 公共仓库的演示不含任何真实用户配置。

## 2. 当前支持范围

| 能力 | 配置级可逆操作 | 导出 | 验证说明 |
| --- | --- | --- | --- |
| Kitty | 固定颜色块，保留全配置其它行 | 明/暗 conf | Kitty 0.51.1 真实配置解析 |
| Ghostty | 固定颜色块，拒绝会覆盖主题的 config-file | 明/暗 conf | 合成配置、文档；原生渲染未测试 |
| Alacritty | TOML colors 字段 | 明/暗 TOML | 合成配置、tomllib 语义读回；原生渲染未测试 |
| Visual Studio Code | JSONC workbench.colorCustomizations | 纯数据主题扩展 | 合成配置、公开 API；原生渲染未测试 |
| VSCodium / Cursor | 同类 VS Code 颜色字段，分别检查实际配置路径 | 可手动评估主题扩展 | 合成配置；派生产品兼容性在真实版本上另验 |
| Foot | 旧 [colors] 或现代 [colors-light/dark]，先识别可确认形态 | 明/暗/dual INI | Foot 1.21 实际旧版语法检查；现代 dual 合成配置 |
| Konsole | 不自动编辑 profiles | .colorscheme | 文件格式；实际 Konsole 未测试 |
| KDE Plasma | 不修改现有布局和任意 system settings | .colors | 公开 KColorScheme 文件；实际 Plasma 选择未测试 |
| Waybar / GTK3 | 不覆盖用户 stylesheet | 限定颜色 CSS | GTK3 真实 CSS parser 验证；GTK4/libadwaita 不假定适用 |
| Neovim / Vim | 不修改 init.vim/lua | 固定 Vim 纯颜色方案 | Neovim 0.13.0 headless 读取真实 highlight |
| 陌生应用 | 限定现存数据字段的本地声明映射 | 不自动生成未知私有格式 | JSONC / TOML / INI fixture，真实应用由贡献者测试 |

原有 GNOME 静态日夜壁纸和 Chrome 本地扩展使用原 `scenepack plan/apply/history/undo`；Plasma 原生 QML 墙纸保留独立实验导出。要生成整个场景的配色 Studio、墙纸、原生应用配色：

```sh
./linux/scenepack apps bundle Tidal-Radio.scenepack radio-bundle
```

该命令只导出新目录（包括明暗两个原生图标主题）。不在不同后端（GNOME、Chrome、应用配置、权限隔离的登录实验）假装一次事务已经完成。

## 3. 为从未见过的应用增加映射

首先查阅真实应用的公开主题文档，确认实际安装版本与配置文件。比如示例 Atlas Notes 是虚构应用，它的 `$XDG_CONFIG_HOME/Atlas/preferences.json` 只有三个现存主题字段；不是对实际产品的兼容声明。可以在自己的临时目录中完整复现：

```sh
lab=$(mktemp -d)
export XDG_CONFIG_HOME="$lab/config" XDG_STATE_HOME="$lab/state"
mkdir -p "$XDG_CONFIG_HOME/Atlas"
cat > "$XDG_CONFIG_HOME/Atlas/preferences.json" <<'EOF'
{
  "theme": {
    "background": "#172334",
    "foreground": "#DDEEFF",
    "accentColor": "#94CBEA"
  },
  "fontSize": 14,
  "layout": "three-column"
}
EOF
./linux/scenepack apps inspect Atlas/preferences.json --format jsonc
./linux/scenepack apps draft-adapter "$lab/atlas.json" \
  --id local-atlas --name 'Atlas Notes (sample)' \
  --target Atlas/preferences.json --format jsonc \
  --docs https://github.com/Phyll1s0/scene-pack/blob/linux-unified-world/linux/APP_ADAPTERS.md \
  --map '["theme","background"]=base' \
  --map '["theme","foreground"]=ink' \
  --map '["theme","accentColor"]=accent'
./linux/scenepack apps check-adapter "$lab/atlas.json"
./linux/scenepack apps plan palette.json --look dark --only local-atlas --adapter "$lab/atlas.json"
```

对照第一节的 apply/verify/undo（保留同一个 `--adapter "$lab/atlas.json"`、模式和选择）；这个 shell 中所有变更留在临时目录，退出 shell 后不影响个人 XDG 设置。也可用 `--format toml` 和 `--format ini`，路径为段名与键名。添加 `--binary` 或 `--desktop-id` 供 discovery 提示；不会执行它们。

### `scene.adapter/1` SDK

```json
{
  "format": "scene.adapter/1",
  "id": "local-atlas",
  "name": "Atlas Notes (sample)",
  "parser": "jsonc",
  "targets": ["Atlas/preferences.json"],
  "bindings": [
    {"path": ["theme", "background"], "role": "base", "encoding": "preserve"},
    {"path": ["theme", "foreground"], "role": "ink", "encoding": "preserve"}
  ],
  "documentation": ["https://github.com/Phyll1s0/scene-pack/blob/linux-unified-world/linux/APP_ADAPTERS.md"],
  "detect": {"binaries": [], "desktop_ids": []},
  "policy": "existing-colors"
}
```

规范设计：
- 不需要编写 Python、插件脚本或 shell。未知应用只能显式绑定已存在、键名符合颜色语义、值为十六进制的字段。原值的颜色写法（#、大小写，以及受支持的 alpha 后缀）尽量保持；不创建未知键、不改布局、字体、快捷键或启动命令。固定五色角色、`ansi:0`–`ansi:15`，或者 `light/base`、`dark/ink` 等显式色板。
- 适配器只接受用户明确指定的 XDG config 下的应用路径。拒绝绝对目录、..、隐藏或敏感目录/字段、超限、非 UTF-8、二进制、硬链接、符号链接、其它账户可写配置。已知应用具备经过维护者评审的固定 upsert 或管理块能力；本地描述符不能启用它们。
- 文档 URL 是贡献者给出的证据链接，CLI 不会访问或确认内容；`check-adapter` 只证明该实际文件满足映射。复杂 KDL/YAML/Lua/私有数据库、主题导入器、主题选择字段、启动参数等暂不开放通用写入。请使用原生 UI 或贡献经过测试的固定 backend。
- 配置通过完整解析、精确编辑源文本及再次语义验证；不重新格式化整个 JSONC 文档。包含/继承导致未知覆盖行为时，适配应拒绝或仅导出。不会提供任意外部文件执行、hook、注入、主题包自带代码。
- 每个本地描述符显式传入。共享 JSON 描述符前核对没有个人路径或敏感数据；未经真实应用版本测试，标记 fixture-only。希望加入内置 registry 的贡献请提供官方文档、真实应用版本、最小脱敏 fixture、预览/应用/原样撤销和保留其它字段的测试，必要时记录运行时结果。

## 4. 系统图标配件：不认识的应用也可沿用同一视觉语义

[原生图标预览](../tests/fixtures/Tidal-Radio-Icon-Preview.html) 中的 24 个标准角色覆盖文件夹/设备/终端/编辑器/设置等，以及一个合成的陌生应用 Scene Notes。这是实际生成的 SVG，不是复制现有应用 logo。所有 SVG 由固定原创几何和经过对比度校验的色板组成，未使用任何应用提供的图像数据。

原生 KDE、GNOME 或其他实现 Freedesktop icon theme lookup 的桌面，以应用 `.desktop` 的 `Icon` 符号名选择图标。景匣只读取你明确选定的桌面项，识别可安全映射且与桌面项 ID 相符的图标名，从公开 `Categories` 推断角色；不读取或执行 `Exec`，不修改原桌面项、真实品牌图标或程序。绝对路径、通用/共享/安全状态图标、隐藏项、符号链接及名称不匹配的项 fail closed。用户可以用 `--role` 覆盖预选角色（仅固定 glyph，不让描述符传入 SVG 代码）。

```sh
# 先检查 apps discover 中的精确 desktop-entry ID；用已有图标主题作为父主题。
./linux/scenepack apps icons-plan palette.json --look dark --inherit Adwaita \
  --desktop-id org.example.SceneNotes.desktop
./linux/scenepack apps icons-export palette.json radio-icons --look dark --inherit Adwaita \
  --desktop-id org.example.SceneNotes.desktop --expect '<icons-plan.digest>'
# 也可以完全不选应用，仅导出系统语义图标；默认继承 hicolor。
./linux/scenepack apps icons-export palette.json radio-icons-standard --look light --inherit hicolor
```

这里 Scene Notes 是虚构 fixture，替换为本机真实桌面项；父主题请按本机当前原生设置修改。生成 `index.theme`、SVG、计划与摘要、可离线打开的 Icon-Preview.html。使用前先阅读输出 README；如愿意试用，由用户自己安装到一个新的 `~/.local/share/icons/ScenePack-...` 目录，进入原生外观设置选择。先选回原主题再删除新增目录即可。未选图标继承指定父主题及 hicolor；不支持主题解析的应用不会改变。**实测真实 GTK3 icon lookup、SVG rasterization，陌生应用符号名命中自有主题、未选项实际来自合成父主题，两种色板通过。** Plasma 原生 UI 选择、GNOME 图标系统实际效果、各私有 UI 仍待实机验证。规范：[Icon Theme](https://specifications.freedesktop.org/icon-theme/latest/) · [Desktop Entry](https://specifications.freedesktop.org/desktop-entry/latest-single/) · [标准图标命名](https://specifications.freedesktop.org/icon-naming/)。

## 5. 故障恢复、性能与边界

计划绑定 XDG root、解析器与描述符、所选配色、输入字节 SHA256、文件身份/权限。每个事务最多 16 份现存配置，每份最大 512 KiB。应用前重建计划，过期计划拒绝写入。日志、原文件备份和拟写入文件在 XDG_STATE_HOME/scenepack/apps-v1 私有目录（0700/0600）；每次写入同目录临时文件并原子替换，fsync，读回；故障逆向恢复可恢复项，保留冲突。中断后先 history/verify，再 undo。日志保留了完整原配置（可能私密），不要复制给别人。日志不会自动清空；如不再需要恢复，可由用户自行管理该私有目录。不要用 sudo。

| 真实环境 | 已验证 | 未验证 |
| --- | --- | --- |
| Debian 13 x86_64 | 实际 CLI 合成配置事务、未知应用、冲突/回滚/symlink、安全边界；原有 Linux 回归 | 用户工作机/全部发行版 |
| Chromium 156 | 实际离线 HTML、日夜、查询、未知映射下载、计划、演示恢复、手机布局 | 各浏览器版本 |
| Qt 6.8.3 | 原生场景真实离屏帧、可选动效、隐藏停止、局部热点 | Plasma 合成器桌面选择、多屏、真实桌面图标输入、功耗 |
| SDDM 0.21 Qt6 | 真实 greeter `--test-mode` 离屏加载图片且有动画 | 生产登录、真实用户/账号/认证、锁屏，均不修改 |
| Kitty、Foot、Neovim、GTK3 | 上表真实配置解析/色组读回 | 都不等于每个应用的整套 GPU/UI 兼容 |

## 6. 参考公开主题接口

- [Kitty 配置](https://sw.kovidgoyal.net/kitty/conf/) · [Ghostty 配置](https://ghostty.org/docs/config/reference) · [Alacritty man page](https://github.com/alacritty/alacritty/blob/master/extra/man/alacritty.5.scd)
- [VS Code 主题色](https://code.visualstudio.com/api/references/theme-color) · [Foot 旧版手册](https://manpages.debian.org/trixie/foot/foot.ini.5.en.html) / [现代手册](https://manpages.debian.org/testing/foot/foot.ini.5.en.html)
- [Konsole 颜色方案](https://docs.kde.org/stable_kf6/en/konsole/konsole/profiles.html) · [KDE 主题规范](https://develop.kde.org/docs/plasma/theme/theme-details/) · [KColorScheme](https://api.kde.org/kcolorscheme.html)
- [Waybar 样式](https://github.com/Alexays/Waybar/blob/master/man/waybar-styles.5.scd.in) · [GTK3 CSS](https://docs.gtk.org/gtk3/css-overview.html) · [Neovim colorscheme](https://neovim.io/doc/user/syntax.html#%3Acolorscheme) · [SDDM theming](https://github.com/sddm/sddm/blob/develop/docs/THEMING.md)

## 7. 可复现测试与演示

```sh
/usr/bin/python3 -I -B -m unittest discover -s tests -p 'test_*.py'
node tests/linux_studio.cjs
./linux/scenepack apps demo Tidal-Radio.scenepack New-Control-Center.html
# 可选：已安装 Playwright 与 Chromium / PySide6-Essentials
python3 tests/adapter_dashboard_browser.py New-Control-Center.html --screenshots new-demo-frames
./linux/scenepack export-plasma Tidal-Radio.scenepack native-preview
python3 tests/qt_scene_preview.py native-preview
# 可选：已有官方安装的 sddm-greeter-qt6；只在临时无认证界面 test mode。
./linux/scenepack apps sddm-lab Tidal-Radio.scenepack
```

原生实际运行时可选复现命令见 [Linux README](README.md)。
