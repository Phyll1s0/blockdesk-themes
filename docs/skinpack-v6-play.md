# ScenePack v6: interactive desktop module prototype

One portable package, three platform-specific hosts. The current implementation
is Linux GTK3 + the actual Wayland `zwlr_layer_shell_v1` BACKGROUND layer inside
ScenePack's isolated Sway session. Keyboard interactivity is NONE; no global
input capture and no normal application window replacement. Periodic drawing
pauses conservatively when an ordinary application is visible; timestamps
permit crops and fishing to progress without continuous rendering.
This is a real interactive background but not yet a system-wide GNOME/KDE
wallpaper replacement, arbitrary HTML runtime, boot/login game or multi-monitor host.

The v6 envelope extends v4 with mandatory `play` and optionally preserves v5
`ui` layout. Existing v1–v5 are unchanged. Each `play` descriptor is strict data
with these fields:

| Field | Value |
|---|---|
| format | `scene.play/1` |
| module | `garden` (only registered engine-owned module) |
| required | Boolean. Required module cannot launch without explicit consent. |
| plots | integer 1–6 |
| growth_seconds | integer 3–3600 |
| fishing_seconds | integer 2–300 |
| palette | exact grass, soil, water, crop, highlight hex RGB values |

Artwork comes from existing validated, hashed PNG asset slots. No paths,
scripts, URLs, HTML, CSS, commands, executable plug-ins or bridge to
files/network/clipboard/application launch are expressible in the play descriptor.
Unknown fields/modules fail closed. Game state has bounded counters and timestamps;
the engine owns the state file, which is not distributed in the pack.
Crop action: empty -> planted at epoch seconds; harvest only at or after growth
duration, clears planted timestamp and increments harvest counter. Fish action:
empty -> cast; reel at or after duration, increments catch count. These same
semantics can be ported with the supplied model tests. No animation simulation while
hidden is needed for idle progression.

Capability table:

| Host | Current status |
|---|---|
| Linux nested Sway | Explicit import `--play`; native background; optional module not started by default. |
| macOS | Shared package parser preserves module, support review blocks required module. No playable host yet. |
| Windows | Host not implemented. MUST mark unsupported, preserve optional module and block required activation. |
| Older clients | Reject unrecognized envelope; explicit `project-v4` emits a loss report including required-play loss. |

Future HTML/CSS/JS engine: ship **trusted renderer code with the application**,
not within downloaded packs. Use WebKitGTK, WKWebView, and WebView2 with local
content and no network, navigation, arbitrary external origin, native commands or
generic file-access bridge. The host exposes only typed module-state actions,
uses platform-native desktop/window placement and lifecycle, and obtains explicit
consent. Platform-specific runtime API and wallpaper surface policy are separate
from this portable data format. XDG isolation is not a general security sandbox.

Linux CI tests use a disposable Sway compositor and real Wayland virtual pointer input,
not click callbacks mocked in Python.

## Anchored illustrated worlds — scene.play/2

The optional, backward-compatible `scene.play/2` module retains all /1 fields
and adds `anchors` plus optional `sprites`. It is still inside the
`scene.pack/6` envelope; engines that understand /1 but not /2 must reject
the new play module rather than silently substitute a different game.

- `anchors` has exactly `dawn`, `day`, `dusk`, `night`. Each specifies
  `plots` (one rectangle per plot) and `fish` (one rectangle). Rectangles
  are `[x,y,width,height]` normalized to the corresponding static authored
  background image. Width/height are bounded .025–.4; all values finite,
  inside the image, and pairwise non-overlapping in each phase. A play target
  is identified by its plot index, not its phase coordinates, so saves survive
  daylight changes. Targets and actual image transform share coordinates.
- Optional `sprites` is a list of one to six crop types, each defining three
  fixed local PNG resources from the same verified archive: seedling, growing,
  ripe. Rendering cycles the crop types across plot indices; the three stages
  use the same planted timestamp and growth timer. Every reference participates
  in the existing strict asset inventory, size/digest and PNG validator.
- The trusted layer renderer handles drawing, cursor hit-testing, local
  persistence and the fixed garden actions. A pack cannot define any input
  function, arbitrary commands, CSS, JavaScript, network URLs, paths to host
  files, or imported code.
- The renderer uses cover positioning where all interaction targets remain
  accessible, and falls back to fitted artwork for extreme output ratios.
  Native HUD elements draw over the art without replacing the soil or water.
- Optional /2 sprites fall back to host-rendered plant symbols if omitted.
  Projection to v4 or to the exact v3 base removes the whole play module and
  reports the semantic loss. The base still carries day/night artwork
  and supported Mac appearance components.

[Jadewater Valley](../examples/jadewater/README.md) is a complete illustrated
authoring example, including four actual generated backgrounds and nine
transparent growth-stage sprites.

## 原生图鉴与互动背景共存

统一 Linux 入口从 Mac 1.11 Workbench 合并后，普通 v6 包的显式 `--play` 让两种原生生境在一个私有 compositor 里协作：后台游戏仍直接用 Wayland background 层，前台 GTK 图鉴由可信底栏打开。点击 Apps、搜索实际已安装程序、明确打开到工作区 2 后，关闭应用或使用 Super+E 回到原有的工作区 1，不重启 compositor、不重建游戏状态。显式工作区切换会取消自动返回。若包另带 v5 声明布局，该布局依然优先。没有主题执行代码、没有主机系统修改。GUI 勾选互动选项和 CLI `--play` 是同一显式许可；跨次启动保存仍需要 `--play-save-dir` 指定私有目录。
