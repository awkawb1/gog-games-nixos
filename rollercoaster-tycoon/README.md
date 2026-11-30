# RollerCoaster Tycoon (GOG) on NixOS

Shared parent folder for the RCT games in this repo - each is its own
package with its own install strategy, grouped here just because
they're the same series.

| Game | Package | Run |
| --- | --- | --- |
| [RollerCoaster Tycoon 2: Triple Thrill Pack](rct2/README.md) | `rollercoaster-tycoon-2` | `nix run .#rollercoaster-tycoon-2` / `just rct2` |
| [RollerCoaster Tycoon 3: Complete Edition](rct3/README.md) | `rollercoaster-tycoon-3` | `nix run .#rollercoaster-tycoon-3` / `just rct3` |

See each game's own README for usage and env vars; see the repo root
README for the shared `.env.example`/`justfile` conventions.

## Why they're installed so differently

- **RCT2** runs through [OpenRCT2](https://openrct2.org/), a full
  reimplementation - the GOG installer is only a source of game data
  (assets, not code), extracted with `innoextract` straight into
  `~/.cache/rct2-data`. No Wine involved.
- **RCT3** has no equivalent reimplementation, so it runs the actual
  Windows game through Wine (erosanix's `mkWindowsAppNoCC`), the same
  pattern `dragon-age-origin` uses.

Both still default to downloading via `lgogdownloader` on first run,
with a `<GAME>_INSTALLER_DIR` env var to sideload a copy you already
have instead - see `MEMORY.md` at the repo root for the reasoning
behind that convention and known gaps specific to RCT3 (executable
name, save persistence) that are still unverified against a real
install.
