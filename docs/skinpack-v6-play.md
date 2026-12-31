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
