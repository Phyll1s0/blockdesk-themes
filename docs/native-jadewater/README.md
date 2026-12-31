# Jadewater Valley — actual native desktop evidence

This is a **gallery of real 1280×720 screenshots from an unprivileged Linux
Sway/GTK session**, not generated UI concepts or browser-mockup captures.

![Native screenshots gallery](native-gallery.jpg)

| Scene | Actual capture |
|---|---|
| Day, empty painted beds | [Day garden](day-garden.jpg) |
| Day, all six beds planted and ripe | [Ripe crops](ripe-garden.jpg) |
| Same state, original moonlit art | [Night garden](night-garden.jpg) |
| Dawn | [Dawn garden](dawn-garden.jpg) |
| Dusk | [Dusk garden](dusk-garden.jpg) |
| Local installed applications and selected app detail | [Album](application-album.jpg) |
| Eight actual shortcut slots, with Foot assigned | [Quick ring](quick-ring.jpg) |
| Native time controls and scene menu | [Night menu](night-menu.jpg) |
| Mapped, interactive local semantic hotspots | [Atlas](world-atlas.jpg) |

The source illustrations and crop sprites are actually ImageGen-generated,
original assets. The visible controls and gameplay state are drawn by native
GTK/Cairo. The five application entries are the actual installed desktop
applications in the CI container, not an invented app collection or a limit
on discovery. The application Explorer and background game are two explicit
launch modes today.

Evidence:
- [Successful native Sway gameplay and Explorer acceptance](https://github.com/Phyll1s0/scene-pack/actions/runs/52948931281),
  including actual Wayland pointer events, visible crop-stage pixel change
  at the background anchor, foreground click isolation/keyboard input,
  paused background drawing, unobstructed top-edge artwork, fish/harvest, four phase changes and persistence
  across process restart.
- [Successful legacy v3/v4/v5 and native Explorer regression](https://github.com/Phyll1s0/scene-pack/actions/runs/52948931220).
- [Raw native gameplay evidence](native-evidence.json) ·
  [Explorer evidence](explore-evidence.json) ·
  [Original PNG and archived JPEG checksums](screenshot-index.json).

The permanently archived JPEGs are direct encodings of real screenshots,
without artwork replacement or overlay editing. The workflow artifact
holds the original PNGs and is subject to GitHub's artifact retention.
Build your own package from the complete
[world source, authoring instructions and Mac compatibility fallback](../../examples/jadewater/README.md).
The gameplay host is not yet a primary-login shell or a system-wide
GNOME/KDE/Windows/macOS wallpaper engine.
