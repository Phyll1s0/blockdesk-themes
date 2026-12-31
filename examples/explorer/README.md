# Paper Garden Explorer · 纸间花园探索版

A portable derivative of the existing original Paper Garden sample. The same four authored phase backgrounds feed the Linux and Mac 1.9 renderers; we added four distinct locally cropped menu views and authored day/night chart PNGs, using only original repository art. The base archive and all previous roles remain intact. No Genshin, Minecraft, or local-only artwork/audio is bundled.

```sh
python3 -B examples/explorer/build_example.py /tmp/paper-garden-explorer.scenepack
./linux/scenepack import /tmp/paper-garden-explorer.scenepack
```

The package's validated v4 `setup: {mode: workspace, start: scene}` suggests the private Explorer landing page. It is **not permission** to modify unrelated applications or the host OS. V5 authored layout packs use the existing v5 renderer rather than this default navigation mode. See [Linux Explorer](../../linux/EXPLORER.md).
