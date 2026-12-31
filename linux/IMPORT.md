# ScenePack · no-AI import

Portable world files are declarative data. No separate conversation, AI account,
runtime code generation, per-app configuration wizard, root grant, or download
script is needed to import supported Linux targets.

## Start

From this repository, with dependencies listed in [ECOSYSTEM.md](ECOSYSTEM.md):

```sh
./linux/scenepack import ~/Downloads/world.scenepack
```

The default opens a nested, isolated Sway session with a temporary private XDG
profile. Closing that session returns to your normal desktop; a disposable
world is cleaned up. A v4 theme may suggest a private exploration landing page via Mac 1.9 setup data; this does not authorize host edits. For explicit opt-in with earlier packs, use `import world.scenepack --explore`, see [Explorer](EXPLORER.md). Use `--session /tmp/new-world` if you want to retain
diagnostics and inspect the generated assets. It is not a process/security
sandbox: manually launched local applications can still use the permissions of
your account. It does not modify your installed compositor, login manager,
default desktop apps, ordinary application profiles, or startup files.

```sh
./linux/scenepack import --gui
./linux/scenepack import ~/Downloads/world.scenepack --gui
```

The real GTK review window lets you choose a file, preview supported components
and discovered safely compatible app targets, and explicitly choose **Launch
isolated world** (default) or **Apply to my apps**. The latter is a single
consolidated authorization for the reviewed targets, not a broad permission.
Optional launcher export:

```sh
./linux/scenepack import --desktop-entry ~/ScenePack-import.desktop
```

This writes a new launcher file only; it does not register MIME types or change
default handlers. You can open it or install it manually after review.

## One approval for compatible host apps

```sh
./linux/scenepack import world.scenepack --plan --phase night
# read target filenames, exact before/after hashes, managed fields,
# skipped adapter reasons, and permissions. Copy the review digest:
./linux/scenepack import world.scenepack --apply-host --phase night --expect REVIEW_DIGEST
# In a terminal, you can omit --expect to see the consolidated review and type APPLY once.
./linux/scenepack import --status
./linux/scenepack import --undo TRANSACTION_ID
```

Automatic selection only succeeds for present, safe, unambiguous **existing**
user-owned config files with known adapter/parser contracts. Adapters recheck
syntax, scope, file identity and permissions. Duplicate or unsafe paths,
ambiguous Ghostty files, and Foot section distinctions are not guessed.
Kitty, Ghostty, Alacritty, Foot (legacy/dual), VS Code, VSCodium, Cursor,
and Rio inline colors are known contracts. Rio's adapter changes only documented
`[colors]` background/foreground/cursor; it refuses custom RIO_CONFIG_HOME and
theme/adaptive/platform overrides. This version verifies Rio's fixture schema,
byte-preservation and undo, not a particular installed binary's rendering.

`--apps kitty vscode` optionally narrows the discovered target set. Existing
local `scene.adapter/1` descriptors may be explicitly included with
`--adapter PATH`; portable theme contents cannot define adapters or commands.
Files are restored in reverse transaction order; later conflicting edits are
preserved by refusing, not overwriting. `--preserve-unrelated` on undo can
restore only managed color fields when the rest of a file changed compatibly.

Authorization covers exactly the reviewed source SHA256, selected adapter
contracts, current configuration path, before/after contents, permissions and
file lease. A stale package or target change refuses without writes. Review
contains no full configuration file contents. Unconfigured/unmapped apps are
left unchanged; no attempt is made to install new apps or create unknown
profiles. Chrome extension loading, optional manually imported app themes,
application restarts and sandbox-specific permissions are genuinely separate.
No sudo, boot, Plymouth, GRUB, display-manager, PAM, credential, system lock or
Apple/Windows privilege operation is performed by either mode.

## v4 component support

When the coordinated `pack/skinpack_v4.py` module is present, the importer
strictly validates its envelope and nested v1–v3 fallback, preserves the original
portable package and uses the normalized base as previously. The report
explicitly separates v4 component coverage. The native GTK dock consumes
bounded shapes, radius, borders, spacing (0–16px), icon size (16–64px),
opacity, fixed bottom layout, supported font families, the five color slots,
and optional background PNG. The native Sway desktop uses validated per-phase background PNGs byte-for-byte. All other fields/components are explicitly
reported rather than silently presented as compatible; a required unsupported
component or field prevents activation. Authored per-phase dock variants and
the validated four-slot HH:MM schedule follow the imported world clock; no
arbitrary GTK CSS or commands enter the renderer. Old v3 packs keep the default
four-phase clock and previous bar behavior. The present renderer does not
implement v4 login, boot, notification, control-center, launcher, or arbitrary
window/toolkit structure.

The isolated host also writes a trusted generated GTK3 user CSS and icon
settings into the session's private XDG config; newly launched GTK3
applications can load this normally. Existing running applications are not
restarted. This does not claim arbitrary application styling, GTK4/libadwaita
support, or any host-wide toolkit theme swap.

## Verification

`tests/test_importer.py` tests one consent, actual config fixture edits and
byte-exact undo, stale package/config refusal, override checks, clean export,
and v4 support (when integrated). `tests/ecosystem_native_smoke.py --entry import
--shots /tmp/native-shots` uses real non-root Wayland/Sway, opens the native
hotbar, terminal, inventory and an independent GTK3 test client that checks
the actual computed background color and icon settings; it changes the phase
without restarting the compositor and checks that outer XDG roots remain
untouched. Add `--v4` after integrating the schema to verify actual authored
dock geometry, color slots and variants. A scoped CI workflow runs those tests.
