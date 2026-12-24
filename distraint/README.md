# DISTRAINT: Deluxe Edition on NixOS

A Nix flake package for DISTRAINT: Deluxe Edition from GOG
(product ID `1180040534`, slug `distraint_deluxe_edition`). It runs
through Wine using erosanix's `mkWindowsAppNoCC`; the single Windows
installer is downloaded on first run and cached outside the Nix store
under `~/.cache/mkWindowsApp`.

**Status: live-tested (2026-12-22).** The installer completed and the
Deluxe executable launched under DXVK. Mouse input works in the menu,
and an in-game save was created.

## Usage

From the repository root:

```sh
nix run .#distraint
# or: just distraint
```

The first run checks for an existing GOG session, downloads the installer,
installs it under Wine, and launches the Deluxe Edition. Subsequent runs
reuse the cached installation.

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
Use your system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#distraint
```

To install from a file you already downloaded, point
`DISTRAINT_INSTALLER_DIR` at the directory containing
`setup_distraint_deluxe_edition_1.1_(45329).exe`:

```sh
DISTRAINT_INSTALLER_DIR=/path/to/distraint-installer nix run .#distraint
```

The package filters for the exact GOG slug `distraint_deluxe_edition`
and matches the game's installer filename, so it won't select another
product from a shared installer directory.

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file. See the root
README for details.

## Notes

- Requires owning DISTRAINT: Deluxe Edition on GOG.
- The installer runs unattended by default. To watch its wizard while
  debugging, edit `flake.nix`'s `callPackage` call for `distraint` to add
  `cliInstall = false;`.
- DXVK is on by default. To use Wine's built-in `wined3d` instead, add
  `enableVulkan = false;` to the game's `callPackage` call in `flake.nix`.
- Launches `deluxe/distraintdeluxe.exe` from that directory.
- PCGamingWiki lists both save data (`savedata.ini`) and settings
  (`settings.ini`) under `%APPDATA%\distraint`; this directory is mapped
  to `~/.local/share/distraint/data`. Both files were observed there after
  the live run. Save creation and persistence across launches are
  confirmed.
- Runs under `gamemoderun` for better CPU/GPU performance while playing.
- To clean up orphaned Wine/FUSE state after a killed or crashed run,
  use `just cleanup` (or `scripts/cleanup-failed-runs.sh`).
