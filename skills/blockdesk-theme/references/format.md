# Blockdesk skin v1

One UTF-8 JSON document, at most 16 MiB. Files are data only. No paths, executables, URLs, app lists, keys or hidden sidecars.

```json
{
  "format": "blockdesk.skin/1",
  "name": "Ice Relay",
  "scene": "orbit",
  "palette": {
    "base": "#091122",
    "surface": "#14243C",
    "accent": "#58EDFF",
    "signal": "#A694FF",
    "ink": "#F0FAFF"
  }
}
```

- Name up to 36 printable characters. Colors in CLI order are backdrop, raised surfaces, primary light, secondary signal and text. Use dark surfaces and bright ink for the alloy renderer. Check badges, icons, file selection and hover contrast.
- `orbit` uses the built-in space scene with its default interactive map. Optional `hotspots` replaces the entire map. Use `switch lake` for the classic timber renderer.
- `embedded` uses an original PNG supplied by the theme and the selected control material. Pack it with `new … --png scene.png --zones zones.json`. The script embeds Base64 in `png` and the array from zones.json in `hotspots`. Use a static, opaque PNG under 12 MiB, 640–6144 pixels wide and 360–4096 tall, 1:1 through 3:1, ≤16 megapixels. Prefer 16:9. Strip private metadata before sharing.
- The app scales the image to cover, aligning left and centering vertically. Leave the bottom 16% clear, keep controls inside the left 80% and away from the top. A 16:9 image may lose its right edge on a laptop. Render a preview for the final check.
- Place 1–16 non-overlapping rectangles using `[left / imageWidth, top / imageHeight, width / imageWidth, height / imageHeight]` measured from top left. Each dimension at least 0.01. Choose only pre-defined actions.

Example zones.json for a case on the left and a console below it

```json
[
  {"action":"folder","rect":[0.07,0.23,0.14,0.09]},
  {"action":"terminal","rect":[0.05,0.42,0.20,0.15]}
]
```

| Action | Result |
| --- | --- |
| folder, chest | Open the workbench in the selected viewer |
| desktop, downloads, applications | Browse that location in the themed cabinet |
| compass, mail, book | Default browser, Mail, Notes |
| terminal, gear, camera, clock | Terminal, System Settings, Photos, Clock |
| light | Toggle night lighting |

The renderer keeps installed app icons recognizable. Changing control shapes, pin logic or adding an action requires a Swift change. A theme cannot grant those powers.

## Materials and app actions

An optional `material` field selects `alloy` (default) or `tape` for the Dock, tooltips and file cabinet. Use a dark surface, a light neon accent and a strong contrasting signal to retain the cassette labels. Hosts older than 0.6 reject this extension. The following actions require 0.6+ and the corresponding installed apps.

| Action | Target app |
| --- | --- |
| arcade | 云·绝区零 |
| assistant | ChatGPT |
| phone | 企业微信 |
| radio | Music.app, without a playback request |

To prototype a shop with original artwork, run `python3 scripts/theme.py new shop.blockskin --name "录像店" --material tape --colors 101113 23242A DEFF38 FF5926 FFF6DD --png scene.png --zones zones.json`. Choose rects from the actual new image. Keep the top band clear for the menu bar and display cutout. `switch tape` is the bundled preset and does not replace the last imported file.

## Finder workbench

Host 0.9.0 has two independent 工作台 settings. 默认用访达打开 selects native Finder for `folder` and `chest`. The target is `~/Desktop/方境 · 工作台`, falling back to the desktop if missing. The host creates no workbench directories. Option-click swaps viewers for one opening.

文件夹图标跟随主题 updates the workbench itself and its existing direct children named 项目, 笔记, 声音 or 影像. It skips symlinks and unrecognized custom icons. The host saves recovery data in `~/Library/Application Support/Blockdesk Workshop/FinderIcons.plist`. Keep this private. Disable icon sync before uninstalling to restore unchanged managed icons. Manually replaced icons are preserved. Theme undo changes the design and leaves these preferences intact.

On normal startup `--finder-workbench` enables both preferences persistently. Use only when both changes are wanted. A `--no-system-change` trial skips icon writes. The portable theme cannot enable either preference.

## Chrome export

Version 0.9.0 exports three independent Chrome components from one validated skin. For a repository checkout, run from the skill directory.

```sh
python3 scripts/theme.py chrome ../../Sixth.blockskin sixth-chrome
```

With `--gallery auto` (default), the bundled video shop image is identified by content hash and gets the studio gallery. Other images use the supplied scene. `--gallery single` always uses the scene. `--gallery studio` explicitly substitutes the bundled illustrations while retaining the theme palette. The new tab rotates gallery frames, with a local numeric preference. A skin embeds only one PNG. Gallery files belong to the exporter. For orbit skins, pass `--orbit-png` when the repository or installed host image is unavailable.

The browser uses the palette for the frame, toolbar, text and accents. Desktop click targets remain Mac-only. The generated folder includes a README for installation, permission scope and removal.
