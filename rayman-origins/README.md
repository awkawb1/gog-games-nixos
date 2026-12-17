# Rayman Origins (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Rayman Origins
(2012, Ubisoft Montpellier) through Wine, using erosanix's
`mkWindowsAppNoCC` - the same pattern as `anachronox`. The game's
files are **not** vendored or fetched during `nix build` - they're
downloaded with `lgogdownloader` the first time you actually run it,
and that install is cached outside the Nix store (in
`$HOME/.cache/mkWindowsApp`) so it persists across rebuilds and
garbage collections.

**Status: verified (2026-12-17).** First run via
`just debug rayman-origins` extracted the installer, ran its bundled
redistributables, launched the game fullscreen at 1920x1080 under
DXVK, and on exit persisted settings (`settings-*.reg`) and a
`Savegame_0` save; a second run reused the cached install layer
without re-extracting. Gameplay beyond the opening menus was not
exercised in that test.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#rayman-origins
# or: just rayman-origins
```

The first run checks whether `lgogdownloader` has a GOG session; if
not, it logs in first. It then downloads the (two-part) installer,
unpacks it, installs its bundled redistributables under Wine, and
launches the game. Subsequent runs reuse the cached Wine install
and just launch it.

Login defaults to lgogdownloader's CLI prompt, which can hit a
CAPTCHA. To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#rayman-origins
```

If you already have the installer files from a prior manual download
(`setup_rayman_origins*.exe` plus its `-1.bin` part, both in one
directory), point the install at them instead of fetching again:

```
RAYMAN_ORIGINS_INSTALLER_DIR=/path/to/installer/files nix run .#rayman-origins
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them
to apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just rayman-origins` instead, a `.env` file
is required (even an empty/all-commented-out one) - see the root
README.

## Notes

- Requires owning the game on GOG.
- Installation unpacks the installer with `innoextract` instead of
  running it under Wine (the same extraction approach this repo's
  `rct2`/`morrowind` use): this
  GOG build's installer aborts in silent mode (`/SILENT` and
  `/VERYSILENT` alike - its `/LOG` output under Wine 11 stops at
  "Current Page: Welcome" with "Failed to proceed to next wizard
  page; aborting") before installing anything, so the unattended
  switches used by `dao`/`rct3` can't work here - the wizard only
  proceeds when clicked through interactively. The parts of a real
  install that matter are reproduced: the bundled MSVC 2008 and
  DirectX Jun2010 redistributables are run under Wine during the
  first-run install (failures only warn - Wine's built-ins cover
  most of it), and the language choice is written to the registry
  directly (see below).
- DXVK is **on** by default - `package.nix` takes an `enableVulkan`
  argument (default `true`). Wine's built-in `wined3d` has major
  rendering issues later in this game; DXVK is also what Proton runs
  it with. To fall back to `wined3d`, edit `flake.nix`'s `callPackage`
  call for `rayman-origins` to add `enableVulkan = false;`.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Sound: Lutris's GOG install script installs native XACT via
  winetricks (`winetricks -q xact`, run automatically at install
  time here) - without it the game can fail to start audio.
  PCGamingWiki notes the game wants the 32-bit XACT libraries and
  that 64-bit Wine prefixes can hit "Sound driver failed to
  initialize"; if you ever see that dialog, that's the first thing
  to suspect.
- Language: the GOG installer ships all languages in one build and
  normally makes you pick one afterwards with `language_setup.exe`
  in the install dir. Here the same registry value is written
  non-interactively at install time (`language = 0`, English, in
  `package.nix`; see the value table in its comments). Edit
  `flake.nix`'s `callPackage` call to pass a different `language`
  value if you want another one - note this rebuilds the cached
  Wine install layer, so the extraction runs again once.
- Saves live in `Documents\My Games\Rayman Origins\Savegame`
  (PCGamingWiki) and are persisted via `fileMap` to
  `~/.local/share/rayman-origins/saves`, same as `dao`'s saves.
  Wine's default `Documents` → `~/Documents` symlink is disabled
  (`enabledWineSymlinks.documents = false`) so your real
  `~/Documents` stays untouched. Per PCGamingWiki, saves can
  occasionally be corrupted/erased by the game itself; it may
  leave a `SavegameCSavegame_<slot>` temp file next to the active
  save, which can be copied over `Savegame_<slot>` to recover.
- Settings (resolution, volume, controls) are **not** files - the
  game keeps them in the registry
  (`HKCU\Software\Ubisoft\RaymanOrigins\Settings`). They are
  persisted across runs by exporting that key (and the `HKLM` key
  holding the language) to `settings-user.reg` /
  `settings-system.reg` under `~/.local/share/rayman-origins/` on
  exit (`winAppPostRun`) and importing them back on launch
  (`winAppPreRun`). Erosanix's own `persistRegistry` option can't
  be used here - upstream forbids combining it with DXVK. You can
  inspect or hand-edit those `.reg` files; delete them to reset
  settings to the install-time defaults.
- Gamepad: per Lutris's script notes, the game supports gamepads
  natively - go to Options and click "Reinitialize" to bind one.
- PCGamingWiki notes a "zoomed in" glitch in the level Tricky
  Treasure (and "Playing in the Shade") on non-widescreen
  resolutions; switching to a panoramic resolution (e.g. 1280x720)
  for those levels works around it. That's a bug in the original
  game, not Wine.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background.
  Run `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the
  repo root) to find and tear down anything orphaned.
