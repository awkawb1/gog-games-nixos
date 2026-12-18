# Anachronox (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Anachronox (2001, Ion
Storm) through Wine, using erosanix's `mkWindowsAppNoCC` - the same
pattern as `dragon-age-origins`. The game's files are **not** vendored
or fetched during `nix build` - they're downloaded with
`lgogdownloader` the first time you actually run it, and that install
is cached outside the Nix store (in `$HOME/.cache/mkWindowsApp`) so it
persists across rebuilds and garbage collections.

**Status: verified.** Confirmed on real runs: silent Inno Setup install
(`anox.exe`), fullscreen scaling inside `gamescope` with autodetected
output/game resolutions and ReShade `u_gl_gamma` brightness correction,
save/settings persistence (`~/.local/share/anachronox/save`), and clean
exit.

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
- No `winetricks` dependencies or DXVK/Vulkan config - this is an OpenGL
  / id Tech 2 (Quake II engine) title, so DXVK doesn't apply and none
  are needed.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing, and
  inside [gamescope](https://github.com/ValveSoftware/gamescope) by
  default (`useGamescope = true`) so the game's 4:3 fullscreen modes
  scale cleanly onto modern widescreen Wayland displays (pillarboxed
  via `-f -S fit`). Unless explicitly overridden in `gamescopeArgs`,
  both resolutions are autodetected at launch:
  - **Output (`-W`/`-H`)**: active display's current mode via
    `wayland-info` (`wl_output`, accounting for 90/270° rotation),
    falling back to `xrandr --current` on X11.
  - **Game (`-w`/`-h`)**: read from `GLOBAL/settings.cfg`'s
    `u_gl_mode` (`0` = `320x240` ... `3` = `640x480` [default] ...
    `8` = `1280x960`, `9` = `1600x1200`). If you change `u_gl_mode`
    in-game, restart the game so gamescope picks up the new virtual
    display size (or set it ahead of time with
    `just set-anachronox-settings u_vid_fullscreen=1 u_gl_mode=8`).
  - **Gamma (`--reshade-effect`)**: `ref_gl.dll` implements
    `u_gl_gamma` via Win32 `SetDeviceGammaRamp`, which is a no-op under
    XWayland/gamescope and makes the game look too dark. Whenever
    `u_gl_gamma` in `GLOBAL/settings.cfg` differs from `1.0` (and no
    `--reshade-effect` is already passed in `gamescopeArgs`), the
    launcher generates a small `anachronox-gamma.fx` shader in
    `~/.local/share/gamescope/reshade/Shaders/` applying
    `pow(color, 1.0 / u_gl_gamma)` in gamescope's compositor. Adjust
    brightness with `just set-anachronox-settings u_gl_gamma=1.8` (higher
    is brighter; restart to apply if changed in-game).
- To customize gamescope flags (e.g. pass explicit `-W`/`-H` on a
  multi-monitor Wayland setup where `wl_output` picks the wrong
  display, explicit `-w`/`-h`, or switch `-S fit` to `-S stretch`),
  override `gamescopeArgs` in `flake.nix`'s `callPackage` call for
  `anachronox` (any resolution flag you pass disables autodetection
  for that pair). To disable gamescope and run directly on Wine's
  native Wayland driver instead (windowed only - see "Fullscreen and
  gamescope" below), set `useGamescope = false;`.
- `graphicsDriver` defaults to `"auto"` when `useGamescope = true`
  (gamescope itself runs natively on Wayland and hosts Wine via its
  internal XWayland server, which requires Wine's `x11drv`) and to
  `"prefer-wayland"` when `useGamescope = false`. Override via
  `flake.nix`'s `callPackage` call for `anachronox` if needed.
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
  Run with no args for help. Validates keys and values before modifying
  any file (rejecting unknown cvars, out-of-range numbers, quotes, or
  bad booleans without writing). Requires the game to have been run at
  least once already, so the files exist - pass `--run` to launch it
  first if it hasn't been (e.g.
  `just set-anachronox-settings --run u_vid_fullscreen=0`).
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.

## Fullscreen and gamescope

The engine only supports a fixed list of old 4:3 resolutions - the
`.bat` launchers bundled with the install (`anox_640gl.bat`,
`anox_800gl.bat`, `anox_1280gl.bat`) top out at `u_gl_mode 8`
(`1280x960`). None of them match a modern widescreen monitor's native
resolution, which breaks fullscreen on direct Wine drivers:

- **Direct `waylanddrv`** (`useGamescope = false`): Wayland outputs only
  expose their native mode (e.g. `1920x1080`), so when the game calls
  `ChangeDisplaySettings` for `1280x960` or `640x480`, Wine rejects it
  with `DISP_CHANGE_BADMODE` (`-2`), causing the engine to abort
  fullscreen and fall back to a windowed `640x480` window. Even without
  a mode switch, Wine's `win32u/window.c` (`is_fullscreen()`) only
  promotes a window to Wayland fullscreen when its rect covers the full
  monitor.
- **Direct `x11drv`/XWayland** (`useGamescope = false`,
  `graphicsDriver = "auto"`): X11 lets Wine fake a smaller virtual
  monitor via XRandR so `ChangeDisplaySettings` succeeds, but the host
  Wayland compositor never resizes or scales the output, leaving a
  small/mispositioned window.

Wrapping the launch in `gamescope` (the default) solves both: gamescope
exposes a virtual XWayland display matching `u_gl_mode` (autodetected
from `GLOBAL/settings.cfg`, defaulting to `640x480`) so
`ChangeDisplaySettings` and fullscreen succeed normally, and gamescope
itself runs fullscreen on the host compositor at its autodetected
resolution (`-W`/`-H` via `wayland-info` / `xrandr`) and scales the
4:3 image cleanly with pillarboxing (`-S fit`). If you run without
`programs.gamescope.capSysNice = true` on NixOS, gamescope may print a
harmless `No CAP_SYS_NICE` warning and continue at normal priority.
