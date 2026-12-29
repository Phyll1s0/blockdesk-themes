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
- `embedded` uses the same configurable alloy controls and an original PNG supplied by the theme. Pack it with `new … --png scene.png --zones zones.json`. The script embeds Base64 in `png` and the array from zones.json in `hotspots`. Use a static, opaque PNG under 12 MiB, 640–6144 pixels wide and 360–4096 tall, 1:1 through 3:1, ≤16 megapixels. Prefer 16:9. Strip private metadata before sharing.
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
| folder, chest | Open the workbench |
| desktop, downloads, applications | Browse that location in the themed cabinet |
| compass, mail, book | Default browser, Mail, Notes |
| terminal, gear, camera, clock | Terminal, System Settings, Photos, Clock |
| light | Toggle night lighting |

The renderer keeps installed app icons recognizable. Changing control shapes, pin logic or adding an action requires a Swift change. A theme cannot grant those powers.
