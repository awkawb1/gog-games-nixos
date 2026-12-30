# gog-games-nixos

Nix derivations for running GOG games on NixOS. One flake at the repo
root exposes every game as a package/app; each game's install logic
lives in its own subdirectory.

## Games

| Game | Package | Run |
| --- | --- | --- |
| [Dragon Age: Origins - Ultimate Edition](dragon-age-origins/README.md) | `dao` | `nix run .#dao` |
| [RollerCoaster Tycoon 2: Triple Thrill Pack](rollercoaster-tycoon/rct2/README.md) | `rct2` | `nix run .#rct2` |
| [RollerCoaster Tycoon 3: Complete Edition](rollercoaster-tycoon/rct3/README.md) | `rct3` | `nix run .#rct3` |
| [Anachronox](anachronox/README.md) | `anachronox` | `nix run .#anachronox` |
| [The Elder Scrolls III: Morrowind - GOTY Edition](morrowind/README.md) | `morrowind` | `nix run .#morrowind` |
| [Rayman Origins](rayman-origins/README.md) | `rayman-origins` | `nix run .#rayman-origins` |
| [Army Men](army-men/README.md) | `army-men` | `nix run .#army-men` |
| [Beneath a Steel Sky](beneath-a-steel-sky/README.md) | `beneath-a-steel-sky` | `nix run .#beneath-a-steel-sky` |
| [BioShock (original)](bioshock/README.md) | `bioshock` | `nix run .#bioshock` |
| [BioShock 2](bioshock-2/README.md) | `bioshock-2` | `nix run .#bioshock-2` |
| [Call of Cthulhu: Dark Corners of the Earth](call-of-cthulhu-dark-corners-of-the-earth/README.md) | `call-of-cthulhu-dark-corners-of-the-earth` | `nix run .#call-of-cthulhu-dark-corners-of-the-earth` |
| [Carmageddon TDR 2000](carmageddon-tdr-2000/README.md) | `carmageddon-tdr-2000` | `nix run .#carmageddon-tdr-2000` |
| [Day of the Tentacle Remastered](day-of-the-tentacle-remastered/README.md) | `day-of-the-tentacle-remastered` | `nix run .#day-of-the-tentacle-remastered` |
| [Deus Ex: Game of the Year Edition](deus-ex/goty/README.md) | `deus-ex` | `nix run .#deus-ex` |
| [Deus Ex: Revision](deus-ex/revision/README.md) | `deus-ex-revision` | `nix run .#deus-ex-revision` |
| [Dex](dex/README.md) | `dex` | `nix run .#dex` |
| [DISTRAINT: Deluxe Edition](distraint/README.md) | `distraint` | `nix run .#distraint` |
| [Dragonsphere](dragonsphere/README.md) | `dragonsphere` | `nix run .#dragonsphere` |
| [Dungeons 2](dungeons-2/README.md) | `dungeons-2` | `nix run .#dungeons-2` |
| [Eschalon: Book I](eschalon-book-i/README.md) | `eschalon-book-i` | `nix run .#eschalon-book-i` |
| [Fallout](fallout/fallout-1/README.md) | `fallout` | `nix run .#fallout` |
| [Fallout 2](fallout/fallout-2/README.md) | `fallout-2` | `nix run .#fallout-2` |
| [Fallout 3: Game of the Year Edition](fallout/fallout-3/README.md) | `fallout-3` | `nix run .#fallout-3` |

See each game's README for install details and env vars,
[rollercoaster-tycoon/README.md](rollercoaster-tycoon/README.md) for
what's shared between the two RCT games, or
[deus-ex/README.md](deus-ex/README.md) for Deus Ex GOTY vs Revision.

## Convenience commands

A `justfile` wraps the common commands - run `just` for the full list
(launching each game, debug runs, cleaning up orphaned wine state,
DAO/Anachronox/Call of Cthulhu settings). It requires a
`.env` file to exist (copy `.env.example` to `.env`, even if you leave
everything commented out) and loads it automatically - every `just`
command, including bare `just`/`just cleanup`, errors out with
"dotenv file not found" otherwise. Requires
[`just`](https://github.com/casey/just) on `$PATH`, or `nix develop`
(it's included there).

Wine-based games (`dao`, `rct3`, `anachronox`, `rayman-origins`, `army-men`, `bioshock`, `bioshock-2`, `call-of-cthulhu-dark-corners-of-the-earth`, `carmageddon-tdr-2000`, `deus-ex`, `deus-ex-revision`, `distraint`, `fallout-3`) use
erosanix's `mkWindowsAppNoCC`, which caches installs outside the Nix
store under `~/.cache/mkWindowsApp`. If a run gets killed or crashes
mid-install, its wine processes and FUSE mount can be left running;
`just cleanup` (or `scripts/cleanup-failed-runs.sh` directly) finds and
tears down anything orphaned (no live parent process) without touching
runs still in progress. Over time, editing a game's `package.nix` also
accumulates superseded layers in `~/.cache/mkWindowsApp`; `just
clean-layers` (pass `-n` to dry-run, or `scripts/clean-unused-layers.sh`
directly) deletes any cached layer not referenced by the current flake's
packages, installed Nix profile launchers, or active runs.

`just debug <game> [winedebug]` runs any game (by its short name, e.g.
`dao`) and captures combined stdout/stderr to `<game>.log` at the repo
root, with no `WINEDEBUG` tracing by default - pass a value to enable
it, e.g. `just debug dao` -> `dao.log`, `just debug rct3 +relay,+seh`
for a narrower trace, or `+all` for everything. These `*.log` files are
gitignored, so there's always just the one known, overwritten-each-time
log per game instead of piling up timestamped ones to clean up by hand.

## Desktop entries

Every package ships a `.desktop` entry (`flake.nix`'s `mkDesktopEntry`
merges one in via `symlinkJoin`/`makeDesktopItem`, on top of the
package's own `$out/bin`), so each game shows up in your desktop's
app launcher/menu - but only once the package is actually installed
into a profile (`environment.systemPackages`, `home.packages`, `nix
profile install`, ...); `nix run`/`nix build` alone won't register it
anywhere, since the `Exec=` line is a bare command name that needs to
already be on `$PATH`. The icon is the generic `applications-games`
placeholder for all twenty-three - the GOG installer (and whatever icon it
carries) isn't fetched until first run, not at `nix build` time, so
there's no redistributable game-specific icon available to point at
here.

## Using this flake as an input

`packages.${system}.<name>` and `apps.${system}.<name>` are normal
flake outputs, so another flake can depend on this repo instead of
cloning it:

```nix
{
  inputs.gog-games-nixos.url = "git+https://gitea.awkawb.cloud/awkawb/gog-games-nixos.git";

  outputs = { self, nixpkgs, gog-games-nixos, ... }: {
    # e.g. in a NixOS config:
    environment.systemPackages = [
      gog-games-nixos.packages.${system}.dao
    ];
  };
}
```

or run one directly without installing it:

```
nix run git+https://gitea.awkawb.cloud/awkawb/gog-games-nixos.git#dao
```

The packages behave exactly the same as running them from this repo
directly - GOG installer files still aren't fetched until first run
(see "Games" above), and the same env vars
(`GOG_LOGIN_METHOD`/`<GAME>_INSTALLER_DIR`) still apply. The `justfile`
recipes (`debug`, `cleanup`, `set-dao-settings`, `set-fallout-settings`,
`set-fallout-2-settings`, ...) are this repo's own convenience wrappers,
not flake outputs - they aren't available to a consuming flake, only the
packages/apps themselves are.

## Adding a new game

1. Create a subdirectory with a `package.nix` (`callPackage`-style,
   taking whatever `pkgs` attrs it needs) and a `README.md` describing
   usage. Related games (e.g. a series) can share a parent folder, like
   `rollercoaster-tycoon/rct2` and `rollercoaster-tycoon/rct3`.
2. Add it to `packages.${system}` (and `apps.${system}` if it should be
   runnable) in the root `flake.nix`, keyed by its short nickname (e.g.
   `dao`, not `dragon-age-origins`) - `just debug` and the other
   justfile recipes assume the flake attribute name and the nickname
   are the same thing, with no separate mapping anywhere. Wrap it in
   `mkDesktopEntry` (same file) for a `.desktop` entry, matching the
   existing games.
3. Add a row to the table above, and a recipe to the justfile.

GOG installer files (`.exe`/`.bin`) are never committed here - every
package here fetches them at runtime via `lgogdownloader` by default,
with an env var (see each game's README and the root `.env.example`) to
sideload a copy you already have instead. Keep your own downloaded
copies outside this repo.
