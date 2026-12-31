# Linux visual polish

This branch continues the validated v4 prototype, not a new OS or a wallpaper mockup.

## Design decisions

- Dock: a single material surface, quieter outline, smaller original role icons, clear labels, real workspace buttons and a compact system panel.
- Different v4 packs can choose geometry, size, spacing, radius, colors and a validated background. Orbit and Paper Garden use different rounded geometry; Brass Atelier is deliberately angular. Legacy packs retain their authored bar and slot artwork. Imported CSS or scripts remain disallowed.
- Inventory: separate world-time controls from an actual installed application catalog. Search and launch retain their existing behavior.
- Import: a neutral two-step review with component counts, explicit partially supported coverage, exact target files and fingerprints, distinct launch and host-apply actions, and undo. The full review remains accessible; there are no new privileged writes.

The pictures from the native installer workflow are captures of real headless Sway/GTK sessions, rather than generated UI concepts. They do not establish physical monitor, login/boot, or arbitrary application-internal styling support.

## Run

```bash
./linux/scenepack import examples/original-worlds/orbit/orbit-v4.scenepack --gui
./linux/scenepack import examples/original-worlds/garden/garden-v4.scenepack
```

The creative generator remains deterministic, the v4 format unchanged. Three updated examples still project byte-exactly to their embedded v3 packs. The importer still binds apply to the exact reviewed digest; no host settings, startup configuration, or main branch changes are required.
