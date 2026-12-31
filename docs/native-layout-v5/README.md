# ScenePack v5 native acceptance

These unchanged 1280 × 720 PNGs were captured by grim inside a real unprivileged nested Wayland/Sway compositor in GitHub Actions, not generated editorial mockups. Both original example packs use the same GTK3/layer-shell renderer and host-owned semantic actions. No actual login manager or physical desktop was modified.

- Source commit: `db1435e43bc83326da17af512bf148b7831a914e`
- [Successful CI run 52887015743](https://github.com/Phyll1s0/scene-pack/actions/runs/52887015743)
- [CI artifact 18297088004](https://github.com/Phyll1s0/scene-pack/actions/runs/52887015743/artifacts/18297088004) (expires after seven days)
- Artifact ZIP SHA-256: `07e2458df060b4ed5dd816c700a3bacfdcdea0b5cbb7650fb13b89afe850fafb`
- [Verified capture, package hashes and runtime outcomes](native-evidence.json)
- Exact verified packages: [Wildcamp](../../examples/skinpack-v5/wildcamp.scenepack) · [Starbridge](../../examples/skinpack-v5/starbridge.scenepack)

| Wildcamp: bottom hotbar + native inventory | Starbridge: right station + native search |
|---|---|
| ![Original Wildcamp desktop](wildcamp-desktop-day.png) | ![Original Starbridge desktop](starbridge-desktop-day.png) |
| ![Arrow-key inventory window](wildcamp-inventory-grid.png) | ![Filtered native command launcher](starbridge-search-command-list.png) |
| ![Real Foot app opened by Enter](wildcamp-application-open.png) | ![Real Foot app opened by Enter](starbridge-application-open.png) |
| ![Same client survives night theme](wildcamp-application-night.png) | ![Same client survives night theme](starbridge-application-night.png) |
| ![Real launcher after night switch](wildcamp-launcher-night.png) | ![Real launcher after night switch](starbridge-launcher-night.png) |

Both packages passed real keyboard navigation/filtering, launch of the discovered installed Foot entry via Enter, geometry and private XDG checks, same-compositor/same-client day-to-night change, Super+D reopening, Escape closing only the launcher and graceful shutdown. Also green: 27 schema/importer/ecosystem tests and genuine v3/v4 native compatibility smoke tests.

Current coverage is nested Linux/Sway. This does not promise physical login or boot replacement, arbitrary third-party UI rewrites, Mac/Windows v5 rendering, or custom executable theme code.
