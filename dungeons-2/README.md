# Dungeons 2 (GOG) on NixOS

Runs the native Linux GOG build of Dungeons 2 (2015, Realmforge Studios)
inside a multi-architecture FHS environment (`buildFHSEnv`). No Wine is
involved.

**Status: live-tested by the user.** The native GOG build launches and
plays well, and the user reports that in-game saves can be resumed across
launches. The expected XDG save directory exists but was empty during a
subsequent inspection, so the exact save-file location has not been
independently confirmed.

## Usage

From the repository root:

```sh
nix run .#dungeons-2
# or: just dungeons-2
```

The first run checks for a GOG session, downloads the Linux installer
(`gog_dungeons_2_2.0.0.1.sh`), extracts `data/noarch` into
`~/.cache/dungeons-2-data`, and launches GOG's `start.sh` inside the FHS
environment. Subsequent runs reuse the extracted copy.

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
Use your system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#dungeons-2
```

To use the Linux installer you already downloaded, point
`DUNGEONS_2_INSTALLER_DIR` at the directory containing
`gog_dungeons_2_2.0.0.1.sh`:

```sh
DUNGEONS_2_INSTALLER_DIR=/path/to/dungeons-2-installer nix run .#dungeons-2
```

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file. See the root README
for details.

## Notes

- Requires owning Dungeons 2 on GOG (product ID `1436885138`).
- Uses the Linux GOG installer only (`--platform linux`); it does not
  download the separate Windows/macOS installers or DLC installers.
- The FHS environment provides 32-bit and 64-bit SDL2, OpenGL, X11,
  audio, and runtime libraries used by the GOG Unity build.
- The launcher links the game's `savegames/` directories to
  `${XDG_DATA_HOME:-~/.local/share}/dungeons-2/savegames`. The user reports
  save/resume works, but no save files were present in that mapped
  directory when inspected, so the exact path is not independently
  confirmed.
- Runs under `gamemoderun` for better CPU/GPU performance while playing.
- To clean up orphaned Wine/FUSE state after a killed or crashed run,
  use `just cleanup` (or `scripts/cleanup-failed-runs.sh`).
