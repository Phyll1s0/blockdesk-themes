# Blockdesk skin v1 · host 0.11.0

A `.blockskin` is one UTF-8 JSON document up to 16 MiB. It contains data only. The host accepts predefined actions and never runs code from a skin. Run the commands below from the directory containing `scripts/`.

```json
{
  "format": "blockdesk.skin/1",
  "name": "Ice Relay",
  "scene": "orbit",
  "material": "alloy",
  "palette": {
    "base": "#091122",
    "surface": "#14243C",
    "accent": "#58EDFF",
    "signal": "#A694FF",
    "ink": "#F0FAFF"
  }
}
```

- Use a nonblank name of up to 36 printable characters. Supply all five `#RRGGBB` colors in the order above for `--colors`. Check contrast on both surfaces.
- Optional `material` selects `alloy` (default) or `tape` controls. The built-in presets are available through `python3 scripts/theme.py switch lake`, `switch orbit` and `switch tape`.
- `orbit` uses the built-in image. An optional `hotspots` array replaces its entire interaction map.
- `embedded` requires a Base64 `png` and a `hotspots` array. Use a static PNG under 12 MiB, 640–6144 pixels wide and 360–4096 tall, between 1∶1 and 3∶1, up to 16 megapixels. Remove private metadata before sharing.
- For a day/night pair, add `--night-png night.png` to the creation command. The optional `nightPng` is a distinct embedded image with the same dimensions as the daytime `png`. Both share one hotspot map including a `light` action. The 16 MiB total limit still applies. Requires Workshop 0.11.0+.
- The desktop fills the screen from the left, centered vertically. Leave space for the menu bar and Dock. Check for cropping on laptop displays.

## Hotspots

In `zones.json`, supply 1–16 non-overlapping rectangles. Each `rect` is `[left, top, width, height]` in fractions of the image, measured from the top left. Stay within the image and use at least 0.01 for each dimension.

```json
[
  {"action":"folder","rect":[0.07,0.23,0.14,0.09]},
  {"action":"terminal","rect":[0.05,0.42,0.20,0.15]}
]
```

| Action | Result |
| --- | --- |
| `folder`, `chest`, `desktop` | Open Desktop in Finder |
| `downloads`, `applications` | Open Downloads or Applications in Finder |
| `compass`, `mail`, `book` | Default browser, Mail, Notes |
| `terminal`, `gear`, `camera`, `clock` | Apple Terminal, System Settings, Photos, Clock |
| `arcade`, `assistant`, `phone`, `radio` | 云·绝区零, ChatGPT, 企业微信, Music |
| `light` | Toggle macOS Light/Dark after user confirmation. Single images stay unchanged. Optional day/night images follow the system. |

```sh
python3 scripts/theme.py new shop.blockskin --name 录像店 --material tape \
  --colors 101113 23242A DEFF38 FF5926 FFF6DD --png scene.png --zones zones.json
python3 scripts/theme.py check shop.blockskin
```

## Finder and Launchpad

The Dock folder opens the real Desktop in Finder. Right-click it for Desktop, Downloads, Documents, Applications or Home. Option-click a folder shortcut to use the themed viewer once. In `tape` mode the Dock app launcher opens Launchpad if installed. It shows the app menu if Launchpad is absent and opens Applications if launching fails. Right-click for the app menu.

To apply native folder icons, choose **访达 → 应用文件夹图标** from the workshop menu. This targets only existing Desktop, Documents, Downloads, Pictures, Movies and Music folders in the user's home directory. The host skips symlinks and existing custom artwork. Finder keeps its own window controls and sidebar.

Reapply after switching themes. Before uninstalling, choose **访达 → 恢复文件夹图标**. Restoration checks each directory and icon against the private record in `~/Library/Application Support/Blockdesk Workshop/FinderFolders.plist` and preserves manual replacements. The equivalent host arguments are `--finder-folders on` and `--finder-folders off`.

## Apple Terminal

The `terminal` action opens the app. To install the separate **六分街 · 唱片** profile, run `swift scripts/terminal.swift apply` on macOS. It copies the current default and startup profiles, retaining fonts and shell settings. New windows use the selected profile. Existing sessions stay open. Run `swift scripts/terminal.swift restore` to revert unchanged selections. Keep the local backup private. See the [Terminal guide](terminal.md).

## Chrome export

From a repository checkout, export to a new directory.

```sh
python3 scripts/theme.py chrome ../../macos/Resources/Sixth.blockskin sixth-chrome
```

The default `--gallery auto` recognizes the bundled video shop PNG by content hash. Its new tab alternates between the teahouse and eclipse, its browser theme uses the teahouse and its Google homepage uses the eclipse. Other skins use their supplied scene. Use `--gallery single` to force one image or `--gallery studio` to select the pair. For orbit skins, supply `--orbit-png` if the built-in image is unavailable.

For a separate composition, add `--browser-png skyline.png`. This exports one landscape PNG under 12 MiB to all three Chrome components and keeps the desktop artwork out of the browser package. The theme palette still comes from the skin. Do not combine this option with `--gallery studio` or `--orbit-png`. If you only intend to update one frame in a working gallery, keep its existing list and replace just that frame and any identical homepage copy after backing them up.

Load the generated `theme/`, `newtab/` and optional `google-site/` components separately. The last component requests access to Google and applies CSS to the homepage and search header. Exporting leaves the browser unchanged. Follow the [Chrome guide](../chrome/README.md) for installation and removal.

`python3 scripts/theme.py undo` switches back to the previous desktop theme. Finder icons, Terminal profiles and Chrome components each have their own recovery steps above.
