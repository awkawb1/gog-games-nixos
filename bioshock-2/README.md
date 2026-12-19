# BioShock 2 (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of BioShock 2
(2010, 2K Marin - the original release, **not** the separate
"BioShock 2 Remastered" 2016 product) through Wine, using
erosanix's `mkWindowsAppNoCC` - the same pattern as `dao` and
`rct3`. The game's files are **not** vendored or fetched during
`nix build` - they're downloaded with `lgogdownloader` the first
time you actually run it, and that install is cached outside the
Nix store (in `$HOME/.cache/mkWindowsApp`) so it persists across
rebuilds and garbage collections.

**Status: verified (2026-12-18).** Two runs: the first installed
silently from local installer files and launched into gameplay
(~8 minutes played, everything working), with settings persisting
to `~/.local/share/bioshock-2/config`; the second (fresh layer,
pruned `fileMap`) confirmed saves (`SaveGames/*.bsb`) and settings
both persist to `~/.local/share/bioshock-2/{saves,config}` on exit.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#bioshock-2
# or: just bioshock-2
```

The first run checks whether `lgogdownloader` has a GOG session; if
not, it logs in first. It then downloads the (four-part) installer,
installs it under Wine, and launches the game. Subsequent runs reuse
the cached Wine install and just launch it.

Extra game arguments pass through, e.g. to skip the intro videos:

```
nix run .#bioshock-2 -- -nointro
```

Login defaults to lgogdownloader's CLI prompt, which can hit a
CAPTCHA. To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#bioshock-2
```

If you already have the installer files from a prior manual download
(`setup_bioshock_2*.exe` plus its `-1.bin`, `-2.bin` and `-3.bin`
parts, all in one directory), point the install at them instead of
fetching again:

```
BIOSHOCK_2_INSTALLER_DIR=/path/to/installer/files nix run .#bioshock-2
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just bioshock-2` instead, a `.env` file
is required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning the game on GOG.
- The install is fully unattended by default (`cliInstall = true`,
  `package.nix`) - no installer GUI appears, using Inno Setup's
  `/SP- /SUPPRESSMSGBOXES /VERYSILENT` switches (confirmed working on
  `setup_bioshock_2_1.5.0.019_(25143).exe`, which also runs its
  bundled DirectX/MSVC redistributables unattended). To
  watch/click through the installer's own wizard instead (e.g. to
  debug an install gone wrong), edit `flake.nix`'s `callPackage`
  call for `bioshock-2` to add `cliInstall = false;`.
- This is the **original** BioShock 2, single-player only: GOG's
  build has no multiplayer folder and no Games for Windows Live
  (no `xlive.dll` ships with it) - it's the Steamworks-based
  binary (`Steam.dll`/`Galaxy.dll` in `SP/Builds/Binaries`)
  adapted for GOG, which is also why its settings folder is the
  Steam one (see Saves below). Minerva's Den and The Protector
  Trials are included in the base game files. The launcher launches
  `SP/Builds/Binaries/Bioshock2.exe` directly, skipping the tiny
  `Bioshock2Launcher.exe` stub next to it.
- DXVK is **on** by default - `package.nix` takes an
  `enableVulkan` argument (default `true`), and the game defaults
  to DirectX 10 under it. To fall back to `wined3d`, edit
  `flake.nix`'s `callPackage` call for `bioshock-2` to add
  `enableVulkan = false;`. If you hit DirectX 10-specific crashes,
  forcing DirectX 9 (PCGamingWiki's fix for the Windows DX10
  crashes) should also work here via argument pass-through:
  `nix run .#bioshock-2 -- -dx9`.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- **Saves and settings persistence**:
  - Saved games live in `Documents\Bioshock2\SaveGames` and are
    persisted via `fileMap` to `~/.local/share/bioshock-2/saves`
    (the `Bioshock2` folder is mapped whole, so saves land in its
    `SaveGames` subdirectory). Wine's default `Documents` →
    `~/Documents` symlink is disabled
    (`enabledWineSymlinks.documents = false`) so your real
    `~/Documents` stays untouched.
  - Settings (`Bioshock2SP.ini`, `User.ini`, `Shared.ini`) live in
    `AppData\Roaming\Bioshock2Steam\` - the Steam-variant folder,
    confirmed by a real run (this GOG build uses the Steamworks
    binary; the plain `Bioshock2\` folder PCGamingWiki lists for
    the Windows/GOG build was never written) - and are persisted
    via `fileMap` to `~/.local/share/bioshock-2/config`. You can
    hand-edit those `.ini` files directly (e.g. FOV/indie
    tweaks PCGamingWiki documents for `User.ini` /
    `Bioshock2SP.ini`); delete the folder to reset to defaults.
- **Long-session crashes**: PCGamingWiki notes the 32-bit exe's
  2 GB address-space limit can cause texture flickering and
  eventual crashes after hours of play (memory fragmentation),
  fixable on Windows with an LAA ("4GB") patcher. That's **not**
  applied here - if you start seeing late-session crashes, that's
  the first thing to suspect (setting Graphics Quality to Low is
  the no-patcher workaround).
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background.
  Run `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the
  repo root) to find and tear down anything orphaned.
