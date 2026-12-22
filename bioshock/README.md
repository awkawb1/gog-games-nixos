# BioShock (original) on NixOS

A Nix flake package for the original 2007 BioShock from GOG
(product ID `2022341186`, slug `bioshock`), **not BioShock Remastered**.
It runs through Wine using erosanix's `mkWindowsAppNoCC`. Installer
files are downloaded on first run with `lgogdownloader` and cached
outside the Nix store under `~/.cache/mkWindowsApp`.

**Status: live-tested (2026-12-22).** The GOG v1.1 installer completed,
and the original game's `Builds/Release/Bioshock.exe` launched with
working graphics and sound. An in-game save was created and successfully
resumed.

## Usage

From the repository root:

```sh
nix run .#bioshock
# or: just bioshock
```

The first run checks for an existing GOG session, downloads the original
BioShock installer, installs it under Wine, and launches the game.
Subsequent runs reuse the cached installation.

Extra game arguments pass through. For example, skip the intro videos:

```sh
nix run .#bioshock -- -nointro
```

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
Use your system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#bioshock
```

To install from files you already downloaded, point
`BIOSHOCK_INSTALLER_DIR` at the directory containing the **original**
`setup_bioshock_1.1_(25450).exe` and its `-1.bin` part:

```sh
BIOSHOCK_INSTALLER_DIR=/path/to/original-bioshock-installers nix run .#bioshock
```

The package filters for the exact GOG slug `bioshock` and matches the
original installer's `setup_bioshock_1.x` filename pattern locally, so
it won't select BioShock 2 or the separate Remastered product by mistake.

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file. See the root
README for details.

## Notes

- Requires owning the original BioShock on GOG.
- The installer runs unattended by default. To watch its wizard while
  debugging, edit `flake.nix`'s `callPackage` call for `bioshock` to add
  `cliInstall = false;`.
- DXVK is on by default for the game's DirectX 9/10 renderers. To use
  Wine's built-in `wined3d` instead, add `enableVulkan = false;` to the
  game's `callPackage` call in `flake.nix`. If needed, force DirectX 9
  with `nix run .#bioshock -- -dx9`.
- Launches `Builds/Release/Bioshock.exe` directly, with that directory
  as the working directory. `-nointro` skips the intro videos.
- Confirmed persistence locations from a live run:
  - Saves in `Documents\Bioshock` are mapped to
    `~/.local/share/bioshock/saves`; a dated `.bsb` save and `AutoSave.bsb`
    appeared under `SaveGames/`.
  - Settings in `%APPDATA%\Bioshock` are mapped to
    `~/.local/share/bioshock/config`.
  - Wine's default `Documents` symlink is disabled, so the host's
    `~/Documents` is left untouched.
  - Reloading the created save worked; persistence across separate
    launcher runs has not yet been checked.
- Runs under `gamemoderun` for better CPU/GPU performance while playing.
- To clean up orphaned Wine/FUSE state after a killed or crashed run,
  use `just cleanup` (or `scripts/cleanup-failed-runs.sh`).
