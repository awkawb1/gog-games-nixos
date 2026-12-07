# Dragon Age: Origins - Ultimate Edition (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Dragon Age: Origins -
Ultimate Edition through Wine. The game's files are **not** vendored or
fetched during `nix build` - GOG downloads require an authenticated
session, which doesn't fit in the Nix build sandbox. Instead, the game is
downloaded and installed with `lgogdownloader` the first time you actually
run it, and that install is cached outside the Nix store (in
`$HOME/.cache/mkWindowsApp`) so it persists across rebuilds and garbage
collections.

## Usage

Run from the repo root (this game is one package in the repo's single flake):

```
nix run .#dao
# or: just dao
```

The first run checks whether `lgogdownloader` has a GOG session; if not, it
logs in first. It then downloads the installer, installs it under Wine
(silently - no installer window shown), and launches the game. Subsequent
runs reuse the cached Wine install and just launch it.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead (opened with `xdg-open`):

```
GOG_LOGIN_METHOD=browser nix run .#dao
```

If you already have the installer files from a prior manual download
(the `setup_dragon_age_origins*.exe` plus its `.bin` parts, all in one
directory), point the install at them instead of fetching again:

```
DAO_INSTALLER_DIR=/path/to/installer/files nix run .#dao
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` (at the repo root) and `source .env` before
`nix run` for them to apply, or set up [direnv](https://direnv.net/) so
they load automatically on `cd`. If you're using `just dao` instead, a
`.env` file is required (even an empty/all-commented-out one) - see the
root README.

```
nix-shell -p direnv --run 'direnv allow'   # one-time, or install direnv any other way
```

An `.envrc` with `dotenv` is already at the repo root - once direnv is
hooked into your shell (`eval "$(direnv hook zsh)"` in `.zshrc`, or the
bash/fish equivalent) and you've run `direnv allow` once, `.env` loads
automatically every time you `cd` into the repo.

Save games and settings are symlinked to
`~/.local/share/dragon-age-origins/saves` so they survive even though the
Wine bottle itself is torn down after each run.

## Notes

- Requires owning the game on GOG (Ultimate Edition unlocks the DLC under
  the same `dragon_age_origins` product).
- `winetricks physx` is installed automatically - the game needs the
  legacy PhysX runtime.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- This runs `bin_ship/DAOrigins.exe` directly, not the top-level
  `DAOriginsLauncher.exe` - the launcher is a known-buggy GUI under Wine
  (it can hang on exit, spinning a wine `mmdevapi` audio thread at ~100%
  CPU indefinitely) and also runs `DAUpdater.exe`, which phones home for
  patches. Run `bin_ship/DAOriginsConfig.exe` separately if you need to
  change graphics settings the launcher would otherwise expose.
- DXVK is **on** by default - `package.nix` takes an `enableVulkan`
  argument (default `true`). To fall back to Wine's built-in `wined3d`
  (OpenGL translation) instead, edit `flake.nix`'s `callPackage` call
  for `dao` to add `enableVulkan = false;` (it isn't passed through
  there currently, so the package's own default applies).
- The install is fully unattended by default (`cliInstall = true`,
  `package.nix`) - no installer GUI appears. To watch/click through the
  installer's own wizard instead (e.g. to debug an install gone wrong),
  edit `flake.nix`'s `callPackage` call for `dao` to add
  `cliInstall = false;`.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- Garbage-collecting unused cached Wine layers: `just clean-layers`
  (pass `-n` to dry-run; or upstream
  `nix run github:emmanuelrosa/erosanix#mkwindowsapp-tools` after
  `nix-collect-garbage`).
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.
- Any setting in `DragonAge.ini` - resolution, fullscreen/windowed, the
  cutscene-positioning fix (see "Known bugs" in `MEMORY.md`), or
  anything else in its `[VideoOptions]`/`[Movies]` sections - can be
  set directly with `just set-dao-settings`, by key name, without going
  through `bin_ship/DAOriginsConfig.exe`:
  ```
  just set-dao-settings ResolutionWidth=1920 ResolutionHeight=1080 FullScreen=0 DisableAspectRatioCorrection=1
  ```
  Run with no args for help. Validates keys and values before modifying
  the file (rejecting unknown keys, out-of-range numbers, or bad
  booleans without writing). Requires the game to have been run at
  least once already, so the file exists - pass `--run` to launch it
  first if it hasn't been (e.g. `just set-dao-settings --run FullScreen=0`).
