set dotenv-load
set dotenv-required
set quiet

[private]
default:
    @just --list

# Dragon Age: Origins - Ultimate Edition
[group('games')]
dao:
    nix run .#dao

# RollerCoaster Tycoon 2: Triple Thrill Pack
[group('games')]
rct2:
    nix run .#rct2

# RollerCoaster Tycoon 3: Complete Edition
[group('games')]
rct3:
    nix run .#rct3

# Anachronox
[group('games')]
anachronox:
    nix run .#anachronox

# Run any game with verbose logging to <game>.log (gitignored) - e.g. `just debug dao`, `just debug rct3 +relay,+seh`
[group('games')]
debug game winedebug="+all":
    WINEDEBUG="{{winedebug}}" nix run ".#{{game}}" 2>&1 | tee "{{game}}.log"

# Clean up orphaned wine/unionfs state from interrupted runs (pass -n to dry-run)
[group('maintenance')]
cleanup *args:
    ./scripts/cleanup-failed-runs.sh {{ args }}

# Set DAO's display settings in DragonAge.ini (no args for help)
[group('maintenance')]
set-dao-settings *args:
    ./scripts/set-dao-settings.py {{ args }}
