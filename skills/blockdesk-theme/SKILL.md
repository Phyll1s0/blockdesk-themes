---
name: blockdesk-theme
description: Design, validate, preview, apply or undo Blockdesk desktop themes. Use for portable .blockskin files, the 湖畔工坊 macOS scene, Dock, cabinet and Finder workbench icons, or matching Chrome themes, new tabs and Google search styles.
---

# Blockdesk theme designer

Match the user's language. Run `scripts/theme.py` from this skill directory with Python 3.9+. Authoring, portable checks and Chrome export work without a Mac. For native previews and desktop changes use [湖畔工坊 0.9.0](https://github.com/Phyll1s0/blockdesk-themes) on macOS. For a local build, set `BLOCKDESK_ENGINE` to the absolute path of its `Contents/MacOS/Workshop` executable.

## Plan the look

- For a requested preset change run `python3 scripts/theme.py switch lake`, `switch orbit` or `switch tape` for the cabin, space station or video shop. For a new theme, select material, lighting, two accents, legible text and recognizable objects. See the [format guide](references/format.md) for allowed actions and coordinates.
- When the brief cites a game or artist, inspect several relevant images, including earlier work if useful. Compare framing, silhouettes, color and texture. Use original or authorized artwork. Compose distinct scenes for the desktop, new tabs and search when requested. Vary viewpoint, light or medium while keeping a common palette.
- Keep the artwork free of captions, logos, fake controls and baked-in Docks. Preserve clear space for the top bar, Dock or search field. Use recognizable symbols and accessible labels. Keep filenames readable and reveal interaction hints on demand with H.

## Make and check

Choose fresh paths in the project. This example uses the built-in orbit scene.

```sh
python3 scripts/theme.py new ice.blockskin --name "Ice Relay" --colors 091122 14243C 58EDFF A694FF F0FAFF
python3 scripts/theme.py check ice.blockskin
python3 scripts/theme.py preview ice.blockskin ice-preview
```

Add `--png scene.png --zones zones.json` to `new` for a custom scene and `--material tape` for cassette controls. Measure zones on the final image. Review all 工坊 previews, 提示, 储物柜, 主题顶栏 and 刘海屏顶栏 at their actual sizes. Check crops, contrast, click targets and notch clearance. Previews use sample files and apps. If the host is unavailable, report which portable checks and browser previews succeeded.

## Apply on Mac

For a requested installation run `python3 scripts/theme.py apply ice.blockskin`. The running host reloads the design, or uses it on next launch. Use `python3 scripts/theme.py undo` to restore the previous selection. Leave login, system Dock and wallpaper preferences alone unless requested. Existing wallpaper and icon sync settings can follow a theme change.

Under the menu bar mark → 工作台, choose independently.

- **默认用访达打开** opens the workbench in native Finder. Option-click the workbench to use the alternate viewer once. The menu also offers 打开储物柜. Finder keeps its own typography and controls.
- **文件夹图标跟随主题** writes real Finder icons to eligible existing folders under `~/Desktop/方境 · 工作台`, including the root. These survive app exit. Turn this setting off to restore icons still managed by the host. See [scope and recovery](references/format.md#finder-workbench).

## Export for Chrome

```sh
python3 scripts/theme.py chrome ice.blockskin ice-chrome --orbit-png /path/to/Orbit.png
```

Omit `--orbit-png` for embedded scenes. See [gallery options](references/format.md#chrome-export) for rotating artwork. Preview the generated `newtab/index.html` locally. Check each frame, narrow windows, the scene toggle and Escape. Report the output path and which components were tested or installed. Export leaves browser settings unchanged.

Install only the requested components, each from its own folder. `theme/` colors the browser frame and tabs. `newtab/` replaces new tabs with local artwork and a Google search form. `google-site/` adds CSS to the Google homepage and search results, requires website access and exposes the background to that origin. Use public-safe artwork. Follow the [Chrome guide](chrome/README.md) for loading and removal. Keep private images, personal screenshots and local configuration out of shared packages.
