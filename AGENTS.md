# AGENTS.md

This file provides guidance to AI coding agents working in this
repository. It is the single source of truth - `CLAUDE.md` and
`GEMINI.md` are thin `@AGENTS.md` shims for agents that look for those
filenames by default; make edits here, not in the shims.

See `MEMORY.md` for working notes - known bugs, open/unverified items,
and design decisions that are more volatile than this file. Check it
before investigating something that touches Wine/installer behavior,
and update it as things are learned or resolved.

## Workflow conventions

- **Always split commits into smaller logical ones** - one bug fix, one
  feature, one new tool, one doc file per commit, not everything
  accumulated in a session bundled together. When a single file has
  multiple interleaved concerns in nearby lines, reconstruct the
  intermediate state by editing forward from the last commit one
  concern at a time rather than committing it all at once.
- **Always keep README.md files updated alongside code changes** -
  every `package.nix`/script/justfile change that alters user-visible
  behavior (a new env var, a changed default, a new command, a new
  failure mode and its fix) should update the relevant README(s) - the
  game's own, the parent-folder README if one exists, and the root
  README if it affects shared conventions - in the same pass, not as a
  separate follow-up.
- **Always add a `Co-Authored-By:` trailer to commits** - credit the AI
  agent/model on every commit (e.g.
  `Co-Authored-By: Antigravity <noreply@google.com>`), matching the
  existing git history.

## Commands

```
just                      # list available recipes
just dao                  # nix run .#dao
just rct2                 # nix run .#rct2
just rct3                 # nix run .#rct3
just anachronox           # nix run .#anachronox
just morrowind            # nix run .#morrowind
just rayman-origins       # nix run .#rayman-origins
just army-men             # nix run .#army-men
just beneath-a-steel-sky  # nix run .#beneath-a-steel-sky
just bioshock              # nix run .#bioshock
just bioshock-2           # nix run .#bioshock-2
just call-of-cthulhu-dark-corners-of-the-earth  # nix run .#call-of-cthulhu-dark-corners-of-the-earth
just carmageddon-tdr-2000  # nix run .#carmageddon-tdr-2000
just day-of-the-tentacle-remastered  # nix run .#day-of-the-tentacle-remastered
just deus-ex               # nix run .#deus-ex
just deus-ex-revision      # nix run .#deus-ex-revision
just dex                   # nix run .#dex
just distraint             # nix run .#distraint
just dragonsphere          # nix run .#dragonsphere
just dungeons-2            # nix run .#dungeons-2
just eschalon-book-i       # nix run .#eschalon-book-i
just fallout               # nix run .#fallout
just fallout-2             # nix run .#fallout-2
just fallout-3             # nix run .#fallout-3
just debug <game> [winedebug]  # same game, logged to <game>.log, WINEDEBUG unset unless passed
just cleanup [-n]          # tear down orphaned wine/unionfs state; -n for dry-run
just clean-layers [-n]     # remove unused ~/.cache/mkWindowsApp layers; -n for dry-run
nix run .#<attr>          # same as above, without just
nix-instantiate --parse <file>.nix  # syntax-check a .nix file (fast, no build)
```

There is no test suite. The practical way to validate a change to a
game's `package.nix` is to actually run it (`just <game>` / `nix run
.#<attr>`) and watch the install/launch succeed - most bugs here are
Wine/installer behavior, not Nix logic, and won't show up from syntax
checking alone.

`just` auto-loads `.env` (via `set dotenv-load`) regardless of whether
direnv or `nix develop`'s shellHook already did - and (via `set
dotenv-required`) refuses to run anything, including `just` with no
args, if `.env` doesn't exist. `nix develop` provides `just` on `$PATH`
even if it isn't installed system-wide. Also `set quiet`, so recipes
don't echo their command lines before running.

## Architecture

One flake (`flake.nix`) at the repo root exposes every game as a
`packages.${system}.<name>` / `apps.${system}.<name>` pair. Each game's
install/run logic lives in its own `package.nix` under a subdirectory
(`dragon-age-origins/`, or grouped under a series parent like
`rollercoaster-tycoon/{rct2,rct3}/` or
`fallout/{fallout-1,fallout-2,fallout-3}/`), `callPackage`-style. `flake.nix` is
the only place that wires a game's package to its attribute name and
`bin/` entry point - check it when adding or renaming a game. Each
package is also wrapped there (`mkDesktopEntry`) with a `.desktop`
entry via `symlinkJoin`/`pkgs.makeDesktopItem`, layered on top of the
package's own `$out/bin` rather than baked into `package.nix` - `Icon`
is a generic placeholder for all of them since no game-specific icon
exists at `nix build` time (the GOG installer isn't fetched until
first run).

GOG installer files (`.exe`/`.bin`) are never fetched during `nix
build` - GOG downloads need an authenticated session, which doesn't fit
the Nix build sandbox. Instead, each package defers to **first run**:

- **Wine-based games** (`dao`, `rct3`, `anachronox`, `rayman-origins`, `army-men`, `bioshock`, `bioshock-2`, `call-of-cthulhu-dark-corners-of-the-earth`, `carmageddon-tdr-2000`, `deus-ex`, `deus-ex-revision`, `distraint`, `fallout-3`)
  use erosanix's `erosanixLib.mkWindowsAppNoCC`. Its `winAppInstall`
  script runs once (outside the sandbox, with network access) to
  download via `lgogdownloader` and install under Wine; `winAppRun`
  launches the actual game binary on every run. Both scripts are plain
  bash embedded in `package.nix` - installed files are cached outside
  the Nix store under `~/.cache/mkWindowsApp` (keyed by content hash),
  so they persist across rebuilds and `nix store gc`, and reused on
  subsequent runs without re-downloading.
- **`rct2`/`morrowind`/`beneath-a-steel-sky`** have no Wine involved:
  each is a thin `writeShellScriptBin` wrapper around a stock
  binary-cached engine reimplementation (`openrct2`, `openmw`,
  `scummvm`). The wrapper downloads the GOG installer with
  `lgogdownloader` on first run and extracts it with `innoextract` into
  its own `~/.cache/<game>-data` dir, then execs the engine pointed at
  that data (`openrct2 --rct2-data-path=...` / `openmw --data-local=...
  --content ...` / `scummvm --path=... sky:sky`). All three engines are
  full reimplementations that only read extracted asset files - they
  never run the original Windows `.exe`, so (unlike the Wine-based
  games) there's no executable-name ambiguity to worry about. `rct2` and
  `morrowind` also take a `useWine` argument (default `false`) that
  switches to erosanix's `mkWindowsAppNoCC` instead (same pattern as the
  Wine-based games above) - still only to produce the data files for the
  native engine binary, never to run the original `.exe`. It exists as a
  fallback in case `innoextract` (which only unpacks files, skipping any
  `[Registry]`/`[Run]` installer script logic) ever turns out to miss
  something `innoextract`-only can't fix. (`beneath-a-steel-sky` omits
  `useWine` since GOG's installer only wraps plain DOS data files with
  no Windows registry/script logic.)
- **`fallout` / `fallout-2`** use nixpkgs' Fallout Community Edition
  engines (`fallout-ce` / `fallout2-ce`) with assets from GOG's Windows
  installers. Their first-run wrappers download `fallout_game` /
  `fallout_2_game` and extract the GOG archive payloads with
  `innoextract --gog` into `~/.local/share/fallout-ce` /
  `~/.local/share/fallout2-ce`. They seed first-run config files
  (`fallout.cfg`+`f1_res.ini` / `fallout2.cfg`+`f2_res.ini`) and launch
  nixpkgs' `fallout-ce` / `fallout2-ce` binaries; the original Windows
  executables are never run.
- **Native GOG Linux games** (`day-of-the-tentacle-remastered`, `dex`,
  `dragonsphere`, `dungeons-2`, `eschalon-book-i`) also skip Wine: a `writeShellScriptBin` wrapper
  downloads GOG's Linux `.sh` installer (`--platform linux`) on first
  run and unpacks `data/noarch` with `bsdtar` into `~/.cache/<game>-data`.
  `Dott` and `Dex.x86` launch as native binaries inside a `buildFHSEnv`;
  Dragonsphere launches nixpkgs' DOSBox 0.74-3 with GOG's DOSBox configs.
  Dungeons 2 uses GOG's Linux `start.sh` launcher inside a multi-arch
  FHS environment. Eschalon: Book I uses GOG's `start.sh` inside a
  multi-arch FHS environment for its native 32-bit binary, with OpenAL
  rebuilt for the game's legacy stack alignment. Cached game data remains
  unpatched across Nix store GC.

A game's own settings-editing script (e.g. `set-dao-settings.py`)
lives next to its `package.nix`, not in `scripts/` (repo-wide tooling
like `cleanup-failed-runs.sh` only) - `installPhase` installs it into
that game's own `$out/bin/set-<game>-settings`, alongside the launcher
symlink, so it's part of the derivation rather than a standalone file.

This flake targets Wayland - defaults (e.g. `anachronox`'s
`useGamescope = true`, running `gamescope` natively on Wayland, with
`graphicsDriver = "prefer-wayland"` when disabled) are chosen for a
Wayland session first. When a game needs a different value under X11,
document the override (what to set, and where - usually `flake.nix`'s
`callPackage` call for that game) in the game's own `README.md` rather
than changing the default, so Wayland stays the out-of-the-box
experience.

Every game follows the same env-var convention for GOG auth and
sideloading, documented in the root `.env.example`:
- `GOG_LOGIN_METHOD=cli|browser` - picks `lgogdownloader`'s login flow.
- `<GAME>_INSTALLER_DIR=/path` - skip `lgogdownloader` entirely and
  install from files already downloaded.

When adding a new game, match this convention rather than inventing a
new one, and update `flake.nix`, the root `README.md` table, and the
game's own `README.md` together (see "Adding a new game" in the root
README for the checklist).

### Wine layer caching gotcha

`mkWindowsAppNoCC` builds/caches wine prefix "layers" under
`~/.cache/mkWindowsApp/<hash>[.incomplete]`, mounted via `unionfs` FUSE
mounts under `/tmp/`. If a `nix run`/`nix build` for a Wine-based game is
killed or crashes mid-install or mid-run, the underlying wine processes
and FUSE mount can be orphaned (reparented to init, `ppid=1`) instead of
cleaned up, along with a stale `.incomplete` cache layer and a
`mkdir`-based lock dir under `/tmp/*.lock`. `scripts/cleanup-failed-runs.sh`
(via `just cleanup`) finds and tears down exactly that state - anything
whose owning process still has a live parent is left alone, so it's safe
to run even while another install is genuinely in progress.
