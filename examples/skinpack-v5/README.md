# Two original, interactive worlds

Two data-only ScenePack v5 layouts share one renderer and the same trusted
system action registry. They are not two separately coded desktop programs.

- **Wildcamp · Lantern Valley:** a pixel-adventure hotbar anchored to the
  bottom; an inventory window shows the installed application catalog in a
  four-column grid. Use arrows and Enter to launch real applications. Esc
  returns to the world. The original pixel landscape depicts a mountain camp,
  river, stepped ridges and a little wooden outpost across four times of day.
- **Starbridge · Orbital Station:** a rounded mission console anchored to the
  right; its command palette opens a list of real applications with a keyboard
  search field. Typing filters that list; arrows and Enter select/open. The
  original space landscape has a shaded ringed planet and geometric station.

The world is not a wallpaper-only theme. The two layout trees are in
[wildcamp.json](wildcamp.json) and [starbridge.json](starbridge.json). Edit
the JSON, generate the file offline, and validate it before use.

```sh
# Repository root, with Python 3 and Pillow:
python3 -I -B examples/skinpack-v5/build_examples.py /tmp/scene-layout-samples
python3 pack/skinpack_v4.py validate /tmp/scene-layout-samples/wildcamp.scenepack
python3 pack/skinpack_v4.py validate /tmp/scene-layout-samples/starbridge.scenepack
./linux/scenepack import /tmp/scene-layout-samples/wildcamp.scenepack --plan
./linux/scenepack import /tmp/scene-layout-samples/wildcamp.scenepack
```

Open the other file instead to switch the shape and placement of the desktop
shell and its application launcher. Both include a byte-exact v3 base from
existing, original repository demo packs. The v5 PNGs and icons are generated
by the trusted offline builder, not executable files carried in the pack.
The deterministic seed and editable JSON make the example worlds reproducible.

These are Linux native private-session prototypes. Their actual application
list depends on what's installed in the host. Import review and supported
application settings remain separate. They do not replace real login, lock,
boot, system Dock or Start Menu, and do not repaint arbitrary app interiors.
No third-party game logo, art, music or code is included.
