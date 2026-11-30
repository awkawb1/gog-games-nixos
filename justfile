set dotenv-load
set dotenv-required
set quiet

[private]
default:
    @just --list

# Dragon Age: Origins - Ultimate Edition
dao:
    nix run .#dragon-age-origins

# RollerCoaster Tycoon 2: Triple Thrill Pack
rct2:
    nix run .#rollercoaster-tycoon-2

# RollerCoaster Tycoon 3: Complete Edition
rct3:
    nix run .#rollercoaster-tycoon-3

# Clean up orphaned wine/unionfs state from interrupted runs (pass -n to dry-run)
cleanup *args:
    ./scripts/cleanup-failed-runs.sh {{ args }}
