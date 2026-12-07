# RollerCoaster Tycoon 3: Complete Edition (GOG) on NixOS

Runs RCT3 (base game + Soaked! + Wild!) through Wine, using erosanix's
`mkWindowsAppNoCC`, the same pattern as `dragon-age-origins`.

**Status: unverified.** This package was written from community Wine
install scripts for this engine, not from a real install - see "Known
gaps" below before relying on it.

## Usage

The GOG installer is DRM-free but not redistributable, so it isn't
fetched or installed during `nix build` - it's downloaded with
`lgogdownloader` the first time you run it. Run from the repo root
(this game is one package in the repo's single flake):

```
nix run .#rct3
# or: just rct3
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the installer, installs it under
Wine (silently - no installer window shown), and launches the game.
Subsequent runs reuse the cached Wine install and just launch it.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#rct3
```

If you already have the installer file from a prior manual download
(`setup_rollercoaster_tycoon_3*.exe`), point the install at it instead of
fetching again:

```
RCT3_INSTALLER_DIR=/path/to/installer/file nix run .#rct3
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root README).
If you're using `just rct3` instead, a `.env` file is required (even an
empty/all-commented-out one) - see the root README.

## Notes

- Restricted to 2 CPU cores via `taskset` - RCT3's engine has a
  resource-loading race that hangs (often stuck on "Collecting
  Resources" at some percentage) on systems with more cores than it
  expects. This is a bug in the original 2004 game itself, not Wine -
  it affects native Windows on modern multi-core machines too. If you
  still see this hang, it's likely the same bug showing up at a
  different stage; try narrowing further with `taskset -c 0`.
- Disables `winealsa.drv` (`WINEDLLOVERRIDES="...;winealsa.drv=d"`) at
  runtime - under Wine 11.0, DirectShow (`devenum`) calling
  `midiOutGetNumDevs()` while loading RCT3's `.wma` music deadlocks in
  `mmdevapi`'s `DriverProc(DRV_FREE)` waiting on `winealsa.drv`'s MIDI
  notification thread, freezing on "Collecting Resources". Game audio
  still runs through `winepulse.drv`.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.
- DXVK is **on** by default - `package.nix` takes an `enableVulkan`
  argument (default `true`). To fall back to Wine's built-in `wined3d`
  (OpenGL translation) instead, edit `flake.nix`'s `callPackage` call
  for `rct3` to add `enableVulkan = false;` (it isn't passed through
  there currently, so the package's own default applies).
- The install is fully unattended by default (`cliInstall = true`,
  `package.nix`) - no installer GUI appears. To watch/click through the
  installer's own wizard instead (e.g. to debug an install gone wrong),
  edit `flake.nix`'s `callPackage` call for `rct3` to add
  `cliInstall = false;`.

## Known gaps

GOG product id 1207659032. Its gogdb.org build manifest confirms the
install root is `GOG Games/RollerCoaster Tycoon 3 Complete Edition` (now
hardcoded in `package.nix`), but that manifest only covers asset depots -
no `.exe` or user-data folder shows up anywhere in it. This build ships
as a classic monolithic Inno Setup installer rather than a Galaxy
depot-based game, so gogdb couldn't settle the two gaps below:

- **Executable name**: assumes the installed game exe is `RCT3plus.exe`
  (the combined-expansions build, since Complete Edition bundles both),
  falling back to `RCT3.exe` if not found. Confirmed working enough to
  boot to a loading screen on a real install, though which of the two
  it found wasn't checked.
- **Save persistence**: not wired up. `dragon-age-origins` uses `fileMap`
  to persist saves outside the ephemeral Wine bottle, but that needs a
  static path and the real one (where RCT3 actually writes saves/settings)
  isn't confirmed yet. Until this is fixed, saves are lost when the game
  exits. After a first real run, find where saves land and this can be
  added.
- **`DXVK_FRAME_RATE=60`** (this engine's simulation speed is tied to
  frame rate and runs too fast uncapped on modern GPUs) is taken from
  community Wine install scripts for RCT3, not yet verified in gameplay.
  (Older community scripts also call for `winetricks quartz`, which was
  removed here because native `quartz.dll` hangs during DirectShow
  audio init on "Collecting Resources" under Wine 11.0; Wine's built-in
  `quartz.dll` is used instead.)

If you hit install or runtime issues, they're likely one of the above -
worth checking first before filing anything upstream.
