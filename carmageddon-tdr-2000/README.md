# Carmageddon TDR 2000 (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Carmageddon TDR 2000
(2000, Torus Games) through Wine, using erosanix's `mkWindowsAppNoCC` -
the same pattern as `army-men` and `rayman-origins`. The game's files
are **not** vendored or fetched during `nix build` - they're downloaded
with `lgogdownloader` the first time you actually run it, and that
install is cached outside the Nix store (in `$HOME/.cache/mkWindowsApp`)
so it persists across rebuilds and garbage collections.

**Status: verified launching to the main menu (2026-12-21)** -
unattended install from local installer files, first-run hardware probe
and launch inside Wine's 1024x768 virtual desktop, and persistence of
`options.txt`, `TDR2000.gfx`, and `TDR2000.snd` to
`~/.local/share/carmageddon-tdr-2000/config/` all worked with a clean
exit. Gameplay past the menus and save-file persistence (`Save/`) were
not exercised yet.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#carmageddon-tdr-2000
# or: just carmageddon-tdr-2000
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the single-file installer, installs
it under Wine, and launches the game. Subsequent runs reuse the cached
Wine install and just launch it.

Extra arguments are forwarded to `TDR2000.exe` (matching GOG's
additional play tasks):

```
nix run .#carmageddon-tdr-2000 -- -f   # Hi-res launch mode
nix run .#carmageddon-tdr-2000 -- -s   # Advanced Settings dialog
```

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#carmageddon-tdr-2000
```

If you already have the installer file from a prior manual download
(`setup_carmageddon_tdr2k*.exe`), point the install at its directory
instead of fetching again:

```
CARMAGEDDON_TDR_2000_INSTALLER_DIR=/path/to/installer/file nix run .#carmageddon-tdr-2000
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just carmageddon-tdr-2000` instead, a `.env`
file is required (even an empty/all-commented-out one) - see the root
README.

## Notes

- Requires owning the game on GOG. The Nosebleed Pack is included in the
  base GOG installer files (no separate DLC download).
- **Unattended install (`cliInstall = true`)**: runs the Inno Setup
  installer with `/LANG=English /SP- /SUPPRESSMSGBOXES` - deliberately
  **without** `/VERYSILENT`, because this GOG installer aborts in silent
  mode (`Failed to proceed to next wizard page; aborting`). The wizard
  window appears briefly and auto-advances unattended to completion. To
  click through the wizard by hand instead (e.g. to debug an install
  issue), edit `flake.nix`'s `callPackage` call for
  `carmageddon-tdr-2000` to add `cliInstall = false;`.
- **Wine virtual desktop (`virtualDesktop = "1024x768"`)**: enabled by
  default (`explorer /desktop=tdr,1024x768`). On Wayland/XWayland
  displays that expose only their native resolution (e.g. a 1920x1080
  laptop panel), a plain launch fails before the menu with
  `TRenderDevice_D3D::EnumCreateDevice FAILED: FindDisplayMode` in
  `dbg.txt` when the game's Direct3D 7 renderer tries to set
  `640x480x16` (nested `gamescope` fails the same way). Inside Wine's
  virtual desktop, mode-setting succeeds and the game reaches the main
  menu. First run performs a hardware-capabilities probe (~1 minute of
  black screen; if prompted to select a rendering device, pick
  `DirectDraw HAL` for your GPU). To change the virtual desktop size or
  disable it for plain fullscreen (e.g. on a multi-mode X11 display),
  edit `flake.nix`'s `callPackage` call for `carmageddon-tdr-2000` to
  set `virtualDesktop = "1280x960";` or `virtualDesktop = "";`.
- **Direct3D 7 / wined3d**: `enableVulkan` is `false` because DXVK only
  covers Direct3D 9/10/11 and has nothing to hook into here; Wine's
  built-in `wined3d` renders the game.
- **Advanced Settings (`-s`)**: if starting a mission crashes, launch
  once with `nix run .#carmageddon-tdr-2000 -- -s` and set MIP filtering
  to none (PCGamingWiki workaround).
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- `graphicsDriver` defaults to `"auto"` (X11/XWayland). Override in
  `flake.nix`'s `callPackage` call (e.g.
  `graphicsDriver = "prefer-wayland";`) if you want to test Wine's
  native Wayland driver.
- **Saves and settings persistence** (via `fileMap`):
  - Saves (`Save/` in the install dir) map to
    `~/.local/share/carmageddon-tdr-2000/save`.
  - Game options (`ASSETS/options.txt`) and the hardware-probe profiles
    (`TDR2000.gfx`, `TDR2000.snd`) map to
    `~/.local/share/carmageddon-tdr-2000/config/` so fresh layers don't
    need to re-probe. Delete those files to reset settings or re-run the
    probe.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.
