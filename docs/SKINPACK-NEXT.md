# SkinPack Next · Linux experiment

A portable world is authored once, then imported without AI. The independent branch combines [v4 format](skinpack-v4.md), [original worlds](../examples/original-worlds/README.md), and [one-action import](../linux/IMPORT.md).

```sh
python3 skills/scene-pack/scripts/create_world.py create /tmp/my-world --style orbit --v4
./linux/scenepack import /tmp/my-world/orbit-v4.scenepack --plan
./linux/scenepack import /tmp/my-world/orbit-v4.scenepack --gui
```

Install Linux dependencies listed in [ECOSYSTEM](../linux/ECOSYSTEM.md). The default runs a private nested Sway session, not the existing desktop or login manager. The single app consent reviews known present adapter contracts; unknown apps are discovered but not modified. See `--apply-host --expect REVIEW_DIGEST` and `--undo TRANSACTION_ID` in [import guide](../linux/IMPORT.md).

The v4 registry includes 15 component roles, authored phases, typed layout/style properties and verified PNG assets. This is a design contract, not a claim that 15 native surfaces are implemented. The current native runtime renders bounded dock fields and exact desktop phase artwork; other v4 fields are reported as partial/unsupported. Previous native panel, inventory, terminal, workspace and isolated GTK3 theming remain available. Existing session does not alter host authenticator, greeter, bootloader, kernel, or application internals. No root access or arbitrary theme script is requested.

Original artwork contact sheets are design previews, not compositor screenshots. Native CI produces compositor screenshots for the validated import path. Older macOS 1.7 reads v3 and earlier only: use the generated v3 counterpart, or explicitly `python3 pack/skinpack_v4.py project INPUT OUTPUT` (loss report). Windows integration remains future work.

## Verified native screenshots

These are unmodified PNGs captured by the integrated [native CI run 52806412047](https://github.com/Phyll1s0/scene-pack/actions/runs/52806412047), tested source `e72052b7844daaac6803431f90c99e1d592b1b7b`, artifact `native-import-screenshots` SHA256 `effde363c1f68d9e7c74c88cabbef1630f6bd1a772326f6b8f61f8d9ac5745b0`. Captured in a non-root headless Sway compositor, not edited mockups or a physical host desktop session.

- [GTK importer review](native-next/import-review.png): disposable app configuration, review then single Apply and exact undo.
- [Orbit day](native-next/orbit-day.png) and [Orbit night](native-next/orbit-night.png): actual generated v4 source drives the desktop after clock switch; all four prepared PNGs matched the packaged source bytes.

![Orbit day runtime screenshot](native-next/orbit-day.png)

![Orbit night runtime screenshot](native-next/orbit-night.png)

![Native import review](native-next/import-review.png)
