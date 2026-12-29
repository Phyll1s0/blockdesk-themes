---
name: blockdesk-theme
description: Design, preview, install, switch or undo Blockdesk desktop themes for the macOS 湖畔工坊 host. Use for natural-language restyling of its desktop scene, Dock and file cabinet, or authoring portable .blockskin files. Does not control Finder internals or the system login screen.
---

# Blockdesk theme designer

Work from the user's style brief. Match their language. Use `scripts/theme.py` relative to this skill directory, with Python 3.9+. The macOS host is available from [Blockdesk Themes](https://github.com/Phyll1s0/blockdesk-themes). The script defaults to the installed host. For a local build, set `BLOCKDESK_ENGINE` to its absolute `Contents/MacOS/Workshop` executable.

## Choose a path

- If the user wants the existing space station or cabin, run `switch orbit` or `switch lake` when they request a change. Run `undo` for the prior selection.
- For a new style, translate the brief into material, light, two distinct accents, legible text and concrete clickable objects. Use the orbit backdrop for suitable variants. For a genuinely different environment, use a landscape PNG the user provides or an original generated scene, with no baked-in Dock, labels or personal content. Read [the format guide](references/format.md) to map its objects.
- Avoid touching the real Dock, login items, application order or other macOS settings to design a skin. Applying a theme only changes the host's theme selection. Keep external publication separate from local theme creation.

## Make and verify

Use fresh paths in the requested project. Run commands such as these from the skill directory, substituting the chosen design and output paths.

```sh
python3 scripts/theme.py new /path/to/ice.blockskin --name "Ice Relay" --colors 091122 14243C 58EDFF A694FF F0FAFF
python3 scripts/theme.py check /path/to/ice.blockskin
python3 scripts/theme.py preview /path/to/ice.blockskin /path/to/fresh-preview
```

For new artwork add `--png scene.png --zones zones.json` to `new`. Use the image's actual coordinates. Review 工坊-1920.png, 工坊-1470.png, 提示.png and 储物柜.png. Fix any contrast or cropping warnings, invisible controls or wrong hit targets. Preview images use a sample Dock and test folders. Never upload private assets or screenshots of the user's real desktop by default.

When the user wants the change applied, run `python3 scripts/theme.py apply /path/to/ice.blockskin`. The running host reloads the scene, Dock and cabinet. A stopped host uses the selection on its next launch. To preview only, omit apply. Without a native renderer, still produce and validate the portable file and describe the missing preview. Report the saved theme path, what was tested, and how to revert via the menu bar house → 桌面风格 or `python3 scripts/theme.py undo`.
