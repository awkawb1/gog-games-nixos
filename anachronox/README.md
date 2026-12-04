# Anachronox (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Anachronox (2001, Ion
Storm) through Wine, using erosanix's `mkWindowsAppNoCC` - the same
pattern as `dragon-age-origins`. The game's files are **not** vendored
or fetched during `nix build` - they're downloaded with
`lgogdownloader` the first time you actually run it, and that install
is cached outside the Nix store (in `$HOME/.cache/mkWindowsApp`) so it
persists across rebuilds and garbage collections.

**Status: unverified.** This package was written from Lutris's
community Wine install script for this game, not from a real install.

## Usage

Run from the repo root (this game is one package in the repo's single flake):

```
nix run .#anachronox
# or: just anachronox
```

The first run checks whether `lgogdownloader` has a GOG session; if
not, it logs in first. It then downloads the installer, installs it
under Wine, and launches the game. Subsequent runs reuse the cached
Wine install and just launch it.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#anachronox
```

If you already have the installer file from a prior manual download
(`setup_anachronox*.exe`), point the install at it instead of fetching
again:

```
ANACHRONOX_INSTALLER_DIR=/path/to/installer/file nix run .#anachronox
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just anachronox` instead, a `.env` file is
required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning the game on GOG.
- The install is fully unattended by default (`cliInstall = true`,
  `package.nix`) - no installer GUI appears, using the same Inno Setup
  `/SUPPRESSMSGBOXES /VERYSILENT` switches as `dao` and `rct3`. Lutris's
  community install script for this game uses `/silent /nogui` instead,
  on the assumption this GOG release predates Inno Setup - but a real
  run shows otherwise (the install dir has `unins000.ini`, an Inno Setup
  uninstaller artifact, alongside GOG's newer Galaxy Client Technology
  helper). To watch/click through the installer's own wizard instead
  (e.g. to debug an install gone wrong), edit `flake.nix`'s
  `callPackage` call for `anachronox` to add `cliInstall = false;`.
- No `winetricks` dependencies or DXVK/Vulkan config - Lutris's script
  doesn't call for any, and this is an id Tech 2 (Quake II engine)
  title that predates widespread Direct3D use, so DXVK likely
  wouldn't apply anyway.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- This flake targets Wayland - `package.nix` defaults `graphicsDriver`
  to `"prefer-wayland"`, so Wine uses its native Wayland driver instead
  of XWayland whenever `WAYLAND_DISPLAY` is set. This matters because
  the game's "fullscreen" is really an old resolution-switch trick (drop
  the display to 640x480, size the window to match) that XWayland
  doesn't honor - the compositor doesn't actually resize, so the window
  ends up small/mispositioned instead of covering the screen. On a
  plain X11 session (no `WAYLAND_DISPLAY`), this setting is a no-op and
  Wine picks `x11drv` either way. If you're on X11 under a Wayland
  compositor (e.g. forcing XWayland) and need the old behavior back,
  edit `flake.nix`'s `callPackage` call for `anachronox` to add
  `graphicsDriver = "auto";`.
- Saves and settings both live under `anoxdata/SAVE` (confirmed against
  a real run) and are persisted to `~/.local/share/anachronox/save` via
  `fileMap`, same as `dao`'s saves. Settings are cvars in two
  `settings.cfg` files - `GLOBAL/` (video/audio, e.g.
  `u_vid_fullscreen`) and `<username>/` (input/camera) - editable
  directly with `just set-anachronox-settings`, by cvar name, without
  going through the in-game menu:
  ```
  just set-anachronox-settings u_vid_fullscreen=0
  ```
  Run with no args for help. Requires the game to have been run at
  least once already, so the files exist - pass `--run` to launch it
  first if it hasn't been (e.g.
  `just set-anachronox-settings --run u_vid_fullscreen=0`).
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.

If you hit a fullscreen/display issue, the `graphicsDriver` note above
is the most likely cause - worth checking first.
