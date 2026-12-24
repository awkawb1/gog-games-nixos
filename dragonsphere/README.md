# Dragonsphere (GOG) on NixOS

Runs the native Linux GOG release of Dragonsphere (1994, MicroProse)
with nixpkgs' DOSBox 0.74-3. No Wine or FHS environment is involved.
The GOG installer supplies the game data and DOSBox configuration; the
launcher uses nixpkgs' DOSBox binary instead of GOG's bundled one.

**Status: live-tested (2026-12-24).** Dragonsphere runs well with nixpkgs
DOSBox 0.74-3; mouse input works in the menu, and resuming from an
in-game save works.

## Usage

From the repository root:

```sh
nix run .#dragonsphere
# or: just dragonsphere
```

The first run checks for a GOG session, downloads the Linux installer
(`gog_dragonsphere_2.0.0.3.sh`, about 79 MiB), and extracts the game data
and GOG DOSBox configs into `~/.cache/dragonsphere-data`. It then launches
nixpkgs' DOSBox using those configs. Subsequent runs reuse the extracted
copy.

The wrapper accepts `--help` and `--version`; other arguments are passed
to DOSBox. For example:

```sh
nix run .#dragonsphere -- --help
```

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
Use your system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#dragonsphere
```

To use a Linux installer you already downloaded, point
`DRAGONSPHERE_INSTALLER_DIR` at the directory containing
`gog_dragonsphere_2.0.0.3.sh`:

```sh
DRAGONSPHERE_INSTALLER_DIR=/path/to/dragonsphere-installer nix run .#dragonsphere
```

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file. See the root
README for details.

## Notes

- Requires owning Dragonsphere on GOG (product ID `1207658927`).
- Uses the Linux GOG build only (`--platform linux`), not the separate
  Windows or macOS installers.
- Uses nixpkgs DOSBox with GOG's `dosboxDragonsphere.conf` and
  `dosboxDragonsphere_single.conf`; it does not run GOG's bundled DOSBox.
- Game data remains unpatched in `~/.cache/dragonsphere-data`.
- Save files (`DRAG000.SAV`–`DRAG099.SAV` and `SAVES.DIR`) are linked to
  `~/.local/share/dragonsphere/saves`. `CONFIG.DRA` and DOSBox's
  `mapper.txt` are linked to `~/.config/dragonsphere`. These paths are
  based on the GOG launcher configuration and PCGamingWiki. `DRAG000.SAV`,
  `DRAG001.SAV`, `SAVES.DIR`, and `CONFIG.DRA` were observed in the mapped
  directories; save/resume works.
- Runs under `gamemoderun` for better CPU/GPU performance while playing.
- To clean up orphaned Wine/FUSE state after a killed or crashed run,
  use `just cleanup` (or `scripts/cleanup-failed-runs.sh`).
