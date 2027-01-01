# ScenePack 1.11: native Linux walkthrough

Actual 1280×720 compositor screenshots captured in the unprivileged Debian Trixie Sway/GTK integration job, not mockups. Captures are compressed to WebP without resizing or editing. Original PNG SHA-256 values are in [screenshot-sources.json](screenshot-sources.json).

Tested commit: [6759268](https://github.com/Phyll1s0/scene-pack/commit/675926807dc45f9e6c2e6380db96254e68714119). [Native interactive test](https://github.com/Phyll1s0/scene-pack/actions/runs/53116617468), [legacy and layout regression](https://github.com/Phyll1s0/scene-pack/actions/runs/53116617458).

## One continuous playable desktop

![Jadewater: visible native controls and planted crop](jadewater-desktop.webp)

Click the visible **Apps** cue to enter the native album.

![Application album](jadewater-album.webp)

The real installed Foot terminal opens on workspace 2, not a fabricated desktop window.

![Actual Foot terminal](jadewater-real-app.webp)

**Super+E** returns to the same persistent garden without closing the app. Closing the last tracked window while on its workspace also returns. Manually switching elsewhere cancels the automatic return. The test checks exact garden state and the unchanged compositor PID; the screenshot illustrates the return.

![Return to same planted garden](jadewater-returned.webp)

[Interactive acceptance evidence](interactive-evidence.json).

## Mac-authored pack compatibility

The **unchanged** Lantern Valley v4 pack authored for the macOS 1.11 workbench renders in the existing Linux native Explorer with its own artwork, palette, and pixel-style hotbar. This is an actual compatible projection, not the Swift renderer running on Linux. The test covers real app launch, local shortcut assignment, phase switching, and return.

![Lantern Valley native Linux Explorer](lantern-valley.webp)

[Lantern Valley acceptance evidence](lantern-evidence.json).

The proof uses a nested Wayland session and does not install or replace the host desktop, login manager, GNOME, or KDE.
