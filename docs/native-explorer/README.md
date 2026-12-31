# Paper Garden · Native Explorer

Actual 1280×720 captures from the unprivileged, disposable Sway + GTK test session. These are not mockups. No private Mac assets or copyrighted game art were added. In the screenshots, the app album shows only the genuine desktop programs installed in the small CI container.

- Tested code: [318d9a0](https://github.com/Phyll1s0/scene-pack/commit/318d9a097ebc41054e99092f209d6452c25dc92f)
- [Complete native Actions run 52936425672](https://github.com/Phyll1s0/scene-pack/actions/runs/52936425672) (success; v3/v4, original v5 layouts, Explorer)
- [Machine-readable assertions](explore-evidence.json): actual immersive fullscreen, eight distinct shortcut positions, compact tiles, native Foot launch and return, phase switch, untouched host XDG.
- Central pixel mean absolute error to the real prepared scene PNG (0–255 scale): day **0.172**, night **0.203** (threshold 12). This guards against a blank client window.
- [Download the original shareable v4 pack](paper-garden-explorer.scenepack). SHA-256: `abab4b598729f2543a7082e662b6c5fccbde7e87ef90620d856a0c8f92c03953`.

## Run

Install the private native dependencies listed in [ECOSYSTEM](../../linux/ECOSYSTEM.md), then:

```sh
./linux/scenepack import docs/native-explorer/paper-garden-explorer.scenepack
```

See [Explorer controls](../../linux/EXPLORER.md). The theme's v4 workspace suggestion opens the trusted host-rendered scene; it cannot install code, specify app commands, or change host desktop permissions.

## Gallery

| Exploration | App album |
|---|---|
| [![Day](garden-scene-day.png)](garden-scene-day.png) | [![Album](garden-album.png)](garden-album.png) |
| [![Night without HUD](garden-scene-night.png)](garden-scene-night.png) | [![World map](garden-map.png)](garden-map.png) |
| [![Empty wheel](garden-wheel-empty.png)](garden-wheel-empty.png) | [![Pinned Foot](garden-wheel-assigned.png)](garden-wheel-assigned.png) |
| [![Day menu](garden-menu-day.png)](garden-menu-day.png) | [![Night menu](garden-menu-night.png)](garden-menu-night.png) |

[Actual Foot application](garden-native-foot.png) opens separately from Explorer and receives ordinary keyboard input; closing it returns to the world. The desktop and imagery remain original Garden art; the user-provided Mac 1.9 theme schema and user branch history are preserved, not its unshared private local artwork.

These tests establish behavior in a private headless Linux compositor. Physical boot/login, production lock screens, multiple monitors and every third-party application are not claimed as tested.
