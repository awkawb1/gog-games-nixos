# Call of Cthulhu: Dark Corners of the Earth (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Call of Cthulhu:
Dark Corners of the Earth (2006, Headfirst Productions) through
Wine, using erosanix's `mkWindowsAppNoCC` - the same pattern as
`bioshock-2` and `dao`. The game's files are **not** vendored or
fetched during `nix build` - they're downloaded with
`lgogdownloader` the first time you actually run it, and that
install is cached outside the Nix store (in
`$HOME/.cache/mkWindowsApp`) so it persists across rebuilds and
garbage collections.

**Status: verified launching to the main menu (2026-12-19)** - silent
install from local installer files, then a fullscreen run at the
detected display resolution. Gameplay past the menus was not
exercised beyond reaching the (in-engine) menu background. See
"Known issues" below for the WMV video limitation.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#call-of-cthulhu-dark-corners-of-the-earth
# or: just call-of-cthulhu-dark-corners-of-the-earth
```

The first run checks whether `lgogdownloader` has a GOG session; if
not, it logs in first. It then downloads the (single-file) installer,
installs it under Wine, and launches the game. Subsequent runs reuse
the cached Wine install and just launch it.

Login defaults to lgogdownloader's CLI prompt, which can hit a
CAPTCHA. To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#call-of-cthulhu-dark-corners-of-the-earth
```

If you already have the installer file from a prior manual download
(`setup_call_of_cthulhu_dark_corners_of_the_earth_1.0(a)_(33564).exe`),
point the install at its directory instead of fetching again:

```
CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR=/path/to/installer/files nix run .#call-of-cthulhu-dark-corners-of-the-earth
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using
`just call-of-cthulhu-dark-corners-of-the-earth` instead, a `.env` file
is required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning the game on GOG.
- The install is fully unattended by default (`cliInstall = true`,
  `package.nix`) - no installer GUI appears, using Inno Setup's
  `/SP- /SUPPRESSMSGBOXES /VERYSILENT` switches. To watch/click
  through the installer's own wizard instead (e.g. to debug an
  install gone wrong), edit `flake.nix`'s `callPackage` call for
  `call-of-cthulhu-dark-corners-of-the-earth` to add
  `cliInstall = false;`.
- The launcher launches `Engine/CoCMainWin32.exe` directly, skipping
  `CoCDCoTELauncher.exe` next to it (the Settings tool - resolution/
  render options). Display settings live in the registry key
  `HKCU\Software\Bethesda Softworks\Call Of Cthulhu DCoTE\Settings`;
  the launcher exports that key to
  `~/.local/share/call-of-cthulhu-dark-corners-of-the-earth/settings-user.reg`
  on exit and re-imports it on the next run (`winAppPreRun`/
  `winAppPostRun` in `package.nix`), and you can hand-edit the values
  there (or delete the file to reset to defaults).
- **Resolution**: the installer's captured settings default to
  800x600, which renders in a corner of a desktop-sized Wine window
  instead of filling it. While `ScreenWidth` is still that 800
  default, `winAppPreRun` bumps the registry resolution to the
  display's current mode (detected via `xrandr`). A resolution later
  chosen in the Settings launcher is left alone.
- Any display setting in that registry export - resolution, refresh
  rate, anti-aliasing (`MultisampleMode`), subtitles
  (`ActivateSubtitles`), adapter/language, or anything else under
  `...\Call Of Cthulhu DCoTE\Settings` - can be set directly with
  `just set-call-of-cthulhu-dark-corners-of-the-earth-settings`, by
  registry value name and in decimal, without going through
  `CoCDCoTELauncher.exe` or hand-editing the UTF-16 `.reg` file:
  ```
  just set-call-of-cthulhu-dark-corners-of-the-earth-settings ScreenWidth=1920 ScreenHeight=1080 RefreshRate=60
  ```
  Run with no args for help. Validates keys and values before
  modifying the file (rejecting unknown keys, out-of-range numbers,
  or values stored in a `.reg` type it doesn't rewrite, without
  writing), edits `settings-user.reg` in place preserving its
  UTF-16 encoding (backed up to `settings-user.reg.bak` first), and
  the next launch's `winAppPreRun` import picks the change up.
  Requires the game to have been run at least once already, so the
  file exists - pass `--run` to launch it first if it hasn't been
  (e.g. `just set-call-of-cthulhu-dark-corners-of-the-earth-settings --run ScreenWidth=1920`).
  Setting `ScreenWidth=800` won't stick (see Resolution above).
  This only edits the registry display settings - the encrypted
  `Options\Configuration.Data` (audio/input options) is untouched;
  change those in the in-game menu or the Settings launcher.
- **60 FPS cap**: the game is unstable above 60 FPS (PCGamingWiki:
  basement stairs crash in the prologue, hung-woman room glitch,
  Hogg's Office bookcase crash - all frame-rate dependent;
  Lutris's GOG script likewise caps at 60). `package.nix` sets
  `DXVK_FRAME_RATE=60` to guarantee the cap regardless of the
  in-game setting or display refresh rate.
- DXVK is **on** by default (a DirectX 9 game; DXVK is also what
  the FPS cap relies on). To fall back to `wined3d`, edit
  `flake.nix`'s `callPackage` call for this game to add
  `enableVulkan = false;`.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- **Saves and settings persistence**: saves
  (`Documents\Bethesda\Call of Cthulhu\`, save files at its root)
  and the encrypted Options config (its `Options\` subdirectory,
  written by the Settings launcher) live under one folder, mapped
  whole via `fileMap` to
  `~/.local/share/call-of-cthulhu-dark-corners-of-the-earth/`. Wine's
  default `Documents` → `~/Documents` symlink is disabled
  (`enabledWineSymlinks.documents = false`) so your real
  `~/Documents` stays untouched.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background.
  Run `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the
  repo root) to find and tear down anything orphaned.

## Known issues

- **Intro/cutscene WMV videos do not play.** Wine 11.0 (stable)'s
  builtin `wmvcore.dll` delay-loads
  `winegstreamer_create_wm_sync_reader`, which is unimplemented -
  calling it aborts `CoCMainWin32.exe` before the menu ("serious
  problem" crash dialog). The bundled native route doesn't work
  either: `Installers/Codecs/WM9Codecs.exe` refuses to install
  without Windows Media Player present, and winetricks has no
  working WMP-codecs verb (`allcodecs` explicitly excludes WMP).
  `package.nix` therefore disables `wmvcore` at launch
  (`WINEDLLOVERRIDES="...;wmvcore=d"`): the ASF reader then fails
  gracefully and the game skips the WMV intros/cutscenes and goes
  straight to the menu/gameplay. Revisit if a future Wine
  implements the sync reader (Wine devel / Proton-GE builds play
  these videos through patched `winegstreamer` instead). Note
  disabling `mfplat` instead does **not** help - the delay-loading
  caller is `wmvcore.dll` (via `qasf.dll`/the MF source reader),
  not `mfplat.dll`.
