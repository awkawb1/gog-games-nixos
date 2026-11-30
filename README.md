# gog-games-nixos

Nix derivations for running GOG games on NixOS. One flake at the repo
root exposes every game as a package/app; each game's install logic
lives in its own subdirectory.

## Games

| Game | Package | Run |
| --- | --- | --- |
| [Dragon Age: Origins - Ultimate Edition](dragon-age-origin/README.md) | `dragon-age-origins` | `nix run .#dragon-age-origins` |
| [RollerCoaster Tycoon 2: Triple Thrill Pack](rollercoaster-tycoon-2/README.md) | `rollercoaster-tycoon-2` | `nix run .#rollercoaster-tycoon-2` |

See each game's README for install details and env vars.

## Adding a new game

1. Create a subdirectory `<game>-gog-nixos/` with a `package.nix`
   (`callPackage`-style, taking whatever `pkgs` attrs it needs) and a
   `README.md` describing usage.
2. Add it to `packages.${system}` (and `apps.${system}` if it should be
   runnable) in the root `flake.nix`.
3. Add a row to the table above.

GOG installer files (`.exe`/`.bin`) are never committed here - they're
either fetched at runtime (`lgogdownloader`, see the Dragon Age package)
or supplied locally via `nix-store --add-fixed` + `requireFile` (see the
RollerCoaster Tycoon package). Keep your own downloaded copies outside
this repo.
