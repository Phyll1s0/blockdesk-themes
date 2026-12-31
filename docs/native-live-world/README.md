# Living Garden: native interactive desktop acceptance

These are authentic `grim` output captures, not concept renders, from
[Native interactive background acceptance](https://github.com/Phyll1s0/scene-pack/actions/runs/52943492419)
on commit `0661ab1485494295f9d7e77e473ff1679e84fe55`. The job used a non-root
Sway headless compositor, GTK3 Cairo layer-shell and real Wayland virtual
pointer/keyboard clients. The package is the actual artifact from that run,
[Living Garden ScenePack](../../examples/living-garden/living-garden.scenepack)
(SHA-256 `66e27db4523aa8ede2dfad35df5a5d189fccdef4baacb6c9aff53afb6c78c72c`).

## Native scene
![Initial garden](garden-empty.png)

Planting seeds via the actual desktop mouse surface:
![Growing garden](garden-growing.png)

A normal full-screen Foot client stays in front. A real typed shell command
wrote a marker inside the disposable session; clicking the covered garden
did not change game state and actual paint counters stopped increasing.
![Foreground application](garden-covered.png)

Returned to the background, harvested a vegetable, caught a fish, then planted
another plot. The status counters both equal 1.
![Harvest and fishing](garden-harvest.png)

The nested session was closed and relaunched; the saved counters and plot were
restored from the selected per-theme local directory.
![Restored game state](garden-restored.png)

[Machine-readable native evidence](native-evidence.json) records all ten
acceptance assertions and the SHA-256 digest of each capture.
The pre-existing v4/v5 native API and import acceptance independently passed.
This proof does not claim a GNOME/KDE/Windows/macOS interactive wallpaper host
yet, nor arbitrary downloaded HTML execution.
