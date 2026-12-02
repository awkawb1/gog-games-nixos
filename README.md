# gog-games-nixos

Nix derivations for running GOG games on NixOS. One flake at the repo
root exposes every game as a package/app; each game's install logic
lives in its own subdirectory.

## Games

| Game | Package | Run |
| --- | --- | --- |
| [Dragon Age: Origins - Ultimate Edition](dragon-age-origin/README.md) | `dragon-age-origins` | `nix run .#dragon-age-origins` |
| [RollerCoaster Tycoon 2: Triple Thrill Pack](rollercoaster-tycoon/rct2/README.md) | `rollercoaster-tycoon-2` | `nix run .#rollercoaster-tycoon-2` |
| [RollerCoaster Tycoon 3: Complete Edition](rollercoaster-tycoon/rct3/README.md) | `rollercoaster-tycoon-3` | `nix run .#rollercoaster-tycoon-3` |
| [Anachronox](anachronox/README.md) | `anachronox` | `nix run .#anachronox` |

See each game's README for install details and env vars, or
[rollercoaster-tycoon/README.md](rollercoaster-tycoon/README.md) for
what's shared between the two RCT games.

## Convenience commands

A `justfile` wraps the common commands - run `just` for the full list
(launching each game, debug runs, cleaning up orphaned wine state,
DAO settings). It requires a
`.env` file to exist (copy `.env.example` to `.env`, even if you leave
everything commented out) and loads it automatically - every `just`
command, including bare `just`/`just cleanup`, errors out with
"dotenv file not found" otherwise. Requires
[`just`](https://github.com/casey/just) on `$PATH`, or `nix develop`
(it's included there).

Wine-based games (`dragon-age-origins`, `rollercoaster-tycoon-3`,
`anachronox`) use
erosanix's `mkWindowsAppNoCC`, which caches installs outside the Nix
store under `~/.cache/mkWindowsApp`. If a run gets killed or crashes
mid-install, its wine processes and FUSE mount can be left running;
`just cleanup` (or `scripts/cleanup-failed-runs.sh` directly) finds and
tears down anything orphaned (no live parent process) without touching
runs still in progress.

`just debug <game> [winedebug]` runs any game (by its short name, e.g.
`dao`) with `WINEDEBUG` set (default `+all`, or pass your own value)
and captures combined stdout/stderr to `<game>.log` at the repo root -
e.g. `just debug dao` -> `dao.log`, `just debug rct3 +relay,+seh` for a
narrower trace. These `*.log` files are gitignored, so there's always
just the one known, overwritten-each-time log per game instead of
piling up timestamped ones to clean up by hand.

## Adding a new game

1. Create a subdirectory with a `package.nix` (`callPackage`-style,
   taking whatever `pkgs` attrs it needs) and a `README.md` describing
   usage. Related games (e.g. a series) can share a parent folder, like
   `rollercoaster-tycoon/rct2` and `rollercoaster-tycoon/rct3`.
2. Add it to `packages.${system}` (and `apps.${system}` if it should be
   runnable) in the root `flake.nix`.
3. Add a row to the table above, and a recipe to the justfile.
4. Add a line for it in the `debug` recipe's `case` statement
   (justfile), mapping its nickname to its flake attribute.

GOG installer files (`.exe`/`.bin`) are never committed here - every
package here fetches them at runtime via `lgogdownloader` by default,
with an env var (see each game's README and the root `.env.example`) to
sideload a copy you already have instead. Keep your own downloaded
copies outside this repo.
