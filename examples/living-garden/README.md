# Living Garden — playable desktop prototype

An original small garden and pond, driven by the new `scene.play/1` descriptor in
a `scene.pack/6` envelope. Plant seeds, return to harvest, cast a fishing line and
reel in. State is local and idle time advances while other applications are open.

```sh
python3 -B examples/living-garden/build.py /tmp/living-garden.scenepack
mkdir -m 700 -p ~/scene-garden-saves
./linux/scenepack import /tmp/living-garden.scenepack --plan
./linux/scenepack import /tmp/living-garden.scenepack --play \
  --play-save-dir ~/scene-garden-saves
```

Requires the existing nested Wayland ecosystem and GTK3 layer-shell/Cairo.
In this prototype, gameplay is drawn by native trusted code on a background layer,
not a web page or a fullscreen foreground app. Normal apps retain input/focus and
cover the background. Without the explicit `--play` opt-in the optional module is
preserved and not started. Without `--play-save-dir`, saves are private to that
session; an explicit existing private directory enables persistence between sessions.

See [v6 portable contract](../../docs/skinpack-v6-play.md).

[Download the actual CI-tested demo pack](living-garden.scenepack) ·
[Native desktop screenshots and verified input/persistence evidence](../../docs/native-live-world/README.md).
