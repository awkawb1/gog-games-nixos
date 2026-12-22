# Deus Ex: Game of the Year Edition (GOG) on NixOS

Runs the GOG, DRM-free build of Deus Ex: Game of the Year Edition
(2000, Ion Storm) through Wine, using erosanix's `mkWindowsAppNoCC`.
For the Revision overhaul mod, see [../revision/README.md](../revision/README.md)
(or [../README.md](../README.md) for how the two packages relate).

The game's files are **not** vendored or fetched during `nix build` -
they're downloaded with `lgogdownloader` the first time you actually run
it, and that install is cached outside the Nix store (in
`$HOME/.cache/mkWindowsApp`) so it persists across rebuilds and garbage
collections.

**Status: verified (2026-12-21).** Verified on Wayland (COSMIC via
XWayland): silent Inno Setup install from local installer files, nGlide
2.10 + DXVK fullscreen scaling (`NGLIDE_RESOLUTION=1`,
`NGLIDE_ASPECT=1`) at native `1920x1080` with 4:3 aspect correction,
`DeusEx.ini`/`User.ini` persistence to `~/.local/share/deus-ex/config/`,
and clean exit. Gameplay past the menus and save-file persistence were
not exercised yet.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#deus-ex
# or: just deus-ex
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads only the base GOTY installer
(`setup_deus_ex_goty*.exe`, ~525 MiB), installs it silently under Wine,
and launches `System/DeusEx.exe`. Subsequent runs reuse the cached Wine
install.

Extra arguments are forwarded to `DeusEx.exe`, e.g.:

```
nix run .#deus-ex -- -safe   # GOG's Safe Mode launch option
```

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#deus-ex
```

If you already have the base GOTY installer from a prior manual download
(`setup_deus_ex_goty*.exe`), point the install at its directory instead
of fetching again:

```
DEUS_EX_INSTALLER_DIR=/path/to/installer/file nix run .#deus-ex
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just deus-ex` instead, a `.env` file is
required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning Deus Ex GOTY Edition on GOG (product ID `1207658995`).
- **Renderer (nGlide 2.10 + DXVK)**: GOG's release ships nGlide 2.10
  (`GlideDrv.GlideRenderDevice` in `DeusEx.ini`). On first install,
  `package.nix` pre-seeds `[FirstRun] FirstRun=1100` and `1024x768x32`
  so the 2000 video wizard doesn't overwrite `GlideDrv` with stock
  `D3DDrv` (which rejects `1920x1080` and falls back to `640x350`), and
  launches with `NGLIDE_RESOLUTION=1` (By desktop), `NGLIDE_ASPECT=1`
  (4:3 aspect correction), `NGLIDE_REFRESH=1` (By desktop), and
  `NGLIDE_SPLASH=0` so nGlide fills a single-mode Wayland panel cleanly
  through DXVK instead of rendering in a top-left `1024x768` box. Any of
  those `NGLIDE_*` env vars can be overridden at launch (e.g.
  `NGLIDE_ASPECT=0` to stretch fullscreen). Override
  `enableVulkan = false;` in `flake.nix`'s `callPackage` call for
  `deus-ex` to fall back to Wine's `wined3d`.
- **Silent install (`cliInstall = true`)**: runs the Inno Setup
  installer with `/SP- /SUPPRESSMSGBOXES /VERYSILENT`, which also
  installs GOG's bundled DirectX, MSVC2012, and MSVC2015
  redistributables. Set `cliInstall = false;` in `flake.nix` to click
  through the wizard by hand.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- `graphicsDriver` defaults to `"auto"` (X11/XWayland). Override in
  `flake.nix`'s `callPackage` call if you want to test Wine's native
  Wayland driver (`graphicsDriver = "prefer-wayland";`).
- **Saves and settings persistence** (via `fileMap`):
  - Saves (`Save/`) map to `~/.local/share/deus-ex/save`.
  - Settings (`System/DeusEx.ini`, `System/User.ini`) map to
    `~/.local/share/deus-ex/config/`. Delete either file to reset it
    from the installed defaults on the next run.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.
