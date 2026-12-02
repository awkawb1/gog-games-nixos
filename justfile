set dotenv-load
set dotenv-required
set quiet

[private]
default:
    @just --list

# Dragon Age: Origins - Ultimate Edition
[group('games')]
dao:
    nix run .#dragon-age-origins

# RollerCoaster Tycoon 2: Triple Thrill Pack
[group('games')]
rct2:
    nix run .#rollercoaster-tycoon-2

# RollerCoaster Tycoon 3: Complete Edition
[group('games')]
rct3:
    nix run .#rollercoaster-tycoon-3

# Anachronox
[group('games')]
anachronox:
    nix run .#anachronox

# Clean up orphaned wine/unionfs state from interrupted runs (pass -n to dry-run)
[group('maintenance')]
cleanup *args:
    ./scripts/cleanup-failed-runs.sh {{ args }}

# Set DAO's display settings in DragonAge.ini (no args for help)
[group('maintenance')]
set-dao-settings *args:
    ./scripts/set-dao-settings.py {{ args }}
