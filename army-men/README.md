# Army Men (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Army Men (1998, The 3DO
Company) through Wine, using erosanix's `mkWindowsAppNoCC` - the same
pattern as `anachronox` and `rayman-origins`. The game's files are
**not** vendored or fetched during `nix build` - they're downloaded with
`lgogdownloader` the first time you actually run it, and that install is
cached outside the Nix store (in `$HOME/.cache/mkWindowsApp`) so it
persists across rebuilds and garbage collections.

**Status: verified (2026-12-18).** Verified through live gameplay
(three campaign missions completed), with the GOG slug (`army_men`,
product ID `1337763972`), silent Inno Setup install, `cnc-ddraw`
fullscreen scaling and cursor alignment, and persistence of saves
(`*.asf`), key/joystick configs (`custom.cfg`, `joystick.cfg`),
`ddraw.ini`, and registry settings (`settings-system.reg`) all working.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#army-men
# or: just army-men
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the installer, installs it under
Wine, sets up `cnc-ddraw`, and launches the game. Subsequent runs reuse
the cached Wine install and just launch it.

To skip the opening intro movie sequence (per the game's own
`ReadMe.txt`), pass `-nomovies`:

```
nix run .#army-men -- -nomovies
```

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#army-men
```

If you already have the installer file from a prior manual download
(`setup_army_men*.exe`), point the install at it instead of fetching
again:

```
ARMY_MEN_INSTALLER_DIR=/path/to/installer/file nix run .#army-men
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just army-men` instead, a `.env` file is
required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning the game on GOG.
- The install is fully unattended by default (`cliInstall = true`,
  `package.nix`) - no installer GUI appears, using Inno Setup's
  `/SP- /SUPPRESSMSGBOXES /VERYSILENT` switches (confirmed working on
  `setup_army_men_2.0.0.6.exe`). To watch/click through the installer's
  own wizard instead (e.g. to debug an install gone wrong), edit
  `flake.nix`'s `callPackage` call for `army-men` to add
  `cliInstall = false;`.
- **DirectDraw wrapper (`cnc-ddraw`)**: enabled by default
  (`useCncDdraw = true`). Army Men is a 1998 640x480 8-bit paletted
  DirectDraw 5 game; GOG's release ships Windows-only `.sdb` shims
  (`ForceDirectDrawEmulation`, `SingleProcAffinity`) that Wine ignores,
  and Wine's built-in DirectDraw commonly hits 8-bit palette corruption
  or broken fullscreen scaling on modern Wayland/X11 displays.
  [cnc-ddraw](https://github.com/FunkyFr3sh/cnc-ddraw) (`v7.1.0.0`) is
  installed alongside `Armymen.exe` with `WINEDLLOVERRIDES="ddraw=n,b"`
  and defaults tuned for modern screens (`fullscreen=true`,
  `maintas=true`, `renderer=opengl`, plus an `[Armymen]` section with
  `maxfps=60`, `maxgameticks=120`, `minfps=-1`,
  `lock_mouse_top_left=true`, `no_dinput_hook=true` — the last two keep
  `cnc-ddraw` from double-scaling `Armymen.exe`'s DirectInput-posted
  640x480 mouse messages or downgrading its exclusive DirectInput mouse
  grab). Its config is seeded
  to `~/.local/share/army-men/ddraw.ini` on first launch so you can
  tweak settings (e.g. `windowed=true`, `renderer=gdi`, or shader
  options) without rebuilding the Wine layer; delete that file to reset
  to defaults. To disable `cnc-ddraw` and fall back to Wine's built-in
  DirectDraw, edit `flake.nix`'s `callPackage` call for `army-men` to
  add `useCncDdraw = false;`.
- **Single-core affinity**: launched with `taskset -c 0` (in addition to
  `cnc-ddraw`'s own `singlecpu=true`) to match GOG's Windows
  `SingleProcAffinity` shim.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- `graphicsDriver` defaults to `"auto"` (X11/XWayland). Override in
  `flake.nix`'s `callPackage` call (e.g. `graphicsDriver =
  "prefer-wayland";`) if you want to test Wine's native Wayland driver.
- **Saves, controls, and registry persistence**:
  - Saved games (`SaveGames/` in the install dir) are persisted via
    `fileMap` to `~/.local/share/army-men/saves`.
  - Custom keyboard and joystick bindings (`custom.cfg`, `joystick.cfg`)
    are synced around each run to `~/.local/share/army-men/config/`.
  - Campaign progress, profiles, and in-game options stored in the
    registry (`Software\The 3DO Company\Army Men`) are exported on exit
    (`winAppPostRun`) to `~/.local/share/army-men/settings-{user,system}.reg`
    and imported back on launch (`winAppPreRun`), matching
    `rayman-origins`. Delete those `.reg` files to reset settings to
    defaults.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.
