# ScenePack 5: declarative layout and trusted actions

V5 adds a **data-only component tree**, not executable code. Existing v1–4
packages still open the same way; old readers reject an unknown v5 rather than
silently pretending they support the new shell. The V5 stored ZIP32 container,
64 KiB manifest, 64 PNGs / 8 MiB per file / 32 MiB total added assets, image
validation, SHA-256 and exact legacy `base.scenepack` rules are inherited from
[the v4 envelope](skinpack-v4.md). V4's strict field allowlist remains
unchanged. No nested v4/v5, scripts, shell commands, app paths, markup, CSS,
URLs, shaders or arbitrary expression evaluation are accepted.

## Author a world

```json
{
  "format": "scene.pack/5",
  "id": "tool-world",
  "name": "Tool World",
  "version": "1.0.0",
  "base": "base.scenepack",
  "components": {"desktop": {"assets": {"background": "assets/day.png"}}},
  "ui": {
    "format": "scene.layout/1",
    "required": true,
    "entry": "inventory",
    "surfaces": {
      "bar": {
        "presentation": "edge",
        "edge": "bottom",
        "width": 900, "height": 86,
        "title": "World tools",
        "style": {"shape": "pixel", "border": 2},
        "root": {"type": "row", "gap": 8, "padding": 8, "children": [
          {"type": "label", "bind": "world.name", "role": "title"},
          {"type": "spacer", "expand": true},
          {"type": "button", "label": "Inventory", "icon": "assets/pack.png",
           "icon_size": 40, "action": {"id": "open", "surface": "inventory"}},
          {"type": "button", "label": "Terminal", "action": {"id": "terminal"}}
        ]}
      },
      "inventory": {
        "presentation": "window",
        "width": 620, "height": 460, "title": "Inventory",
        "root": {"type": "column", "gap": 12, "padding": 12, "children": [
          {"type": "search", "label": "Find applications"},
          {"type": "collection", "source": "apps.installed", "label": "Applications",
           "arrangement": "grid", "columns": 4, "expand": true},
          {"type": "button", "label": "Done", "action": {"id": "close"}}
        ]}
      }
    }
  }
}
```

The build command computes `files` (do not provide it yourself), merging all
component and layout asset references before enforcing archive limits. Buttons
may omit optional `icon`; `icon_size` is 16–64 (default 28). All artwork
references are fixed validated `assets/<slug>.png` names.

## Grammar and limits

Exactly one persistent edge and one to three ordinary windows; `entry` is
the engine-owned launcher shortcut target and must reference a window. Each
surface has a title, width and height. Horizontal edge thickness is 36–240
logical pixels with width intent 160–1920; vertical edges reverse these axes.
Windows have width 240–1440 and height 180–960. **Dimensions are intent, not
a pixel-exact or workarea guarantee:** the native renderer may clamp/reflow,
stretch the long edge to the workarea, or choose a readable foreground when
the authored contrast is inadequate. Surface `style` may contain shape
(pixel/rectangle/rounded), radius (0–40), border (0–8), and the same color
slots/roles as v4. They are numeric/enum design data, not native CSS.

Each node has a type and optionally a per-surface unique slug id, boolean
expand, align (start, center, end, fill) and role (title, eyebrow, body, muted,
surface, accent). No other implicit fields:

| Node | Specific fields |
|---|---|
| row / column | children (nonempty array), optional gap/padding 0–24 |
| label | exactly one text (120 characters) or bind |
| button | label, typed action; optional icon, icon_size |
| collection | source `apps.installed`, label, arrangement grid/list; optional columns 2–6 (grid only) |
| search | label; filters the collection on the same window |
| spacer | no specific fields |
| image | asset, width/height 16–256 |

Strings are printable bounded plain text. Up to 128 total nodes, depth 12;
no search or collection on the non-focusable persistent edge. A window may
contain at most one search and one collection; search requires a collection.
The only bindings are `world.name`, `world.phase`, `clock.local`,
`workspace.active`. The renderer owns installed-application data and launch
IDs; packs may not provide application executables, command lines or paths.
The engine must bound its installed-app collection and keep user focus and
exit routes available independently of the pack.

## Actions

Only deliberate interaction with a native button or installed app item
may invoke the engine operations below; no on-load, timed or chained actions.

- `{"id":"open","surface":"inventory"}` (window id in this same validated tree)
- `{"id":"close"}` (window only)
- `{"id":"terminal"}` (trusted shell launcher)
- `{"id":"follow_clock"}`
- `{"id":"preview_phase","phase":"night"}` (four registered names)
- `{"id":"workspace","number":2}` (1–3)

An installed-app item's deliberate keyboard/pointer activation launches the
actual enumerated local app through the engine. Query text and displayed
metadata never become a command. Search and collection state are local to the
native window. No host settings or other app layouts are modified by SceneLayout.

## Import and compatibility

The Linux import plan reports `v5:layout` as a **native session plan** when
the platform has a renderer. Runtime readiness still needs tools, an ordinary
display/headless compositor and a successful native probe. Plan output contains
the validated layout and the referenced PNG checksums; the private preparation
writes `assets/layout.json` and verified `assets/layout-art/*.png`. One-click
launch uses this private state. The optional host app configuration transaction
still binds the source bytes and its original precise adapter plan to a
review digest; changing the layout changes the source digest.

V5 custom edge replaces the v4 dock component rather than claiming to apply
its legacy styles too. An optional v4 dock is marked superseded. Required
layout plus required legacy dock is a conflict and cannot be applied.
Optional layout (`required:false`) may choose the required legacy dock as a
reported fallback. On platforms without a renderer, required layout is
unsupported; optional layout is omitted with its fallback explicitly reported.
This project does not provide an actual Mac/Windows v5 shell, login manager,
lock screen, boot or arbitrary in-app UI replacement. v4 projection preserves
visual component data and discards only the new layout and layout-exclusive
assets; legacy projection retains the exact base bytes. Neither pretends to
preserve the full v5 experience.

```sh
# The existing portable-envelope CLI supports both 4 and 5.
python3 -I -B pack/skinpack_v4.py build manifest.json source new.scenepack
python3 -I -B pack/skinpack_v4.py validate new.scenepack
python3 -I -B pack/skinpack_v4.py project-v4 new.scenepack old-v4.scenepack
python3 -I -B pack/skinpack_v4.py project new.scenepack old-legacy.scenepack
./linux/scenepack import new.scenepack --plan
./linux/scenepack import new.scenepack --gui
```
