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

# Run any game with verbose logging to <game>.log (gitignored) - e.g. `just debug dao`, `just debug rct3 +relay,+seh`
[group('games')]
debug game winedebug="+all":
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{game}}" in
      dao) attr=dragon-age-origins ;;
      rct2) attr=rollercoaster-tycoon-2 ;;
      rct3) attr=rollercoaster-tycoon-3 ;;
      anachronox) attr=anachronox ;;
      *) echo "Unknown game: {{game}}" >&2; exit 1 ;;
    esac
    WINEDEBUG="{{winedebug}}" nix run ".#$attr" 2>&1 | tee "{{game}}.log"

# Clean up orphaned wine/unionfs state from interrupted runs (pass -n to dry-run)
[group('maintenance')]
cleanup *args:
    ./scripts/cleanup-failed-runs.sh {{ args }}

# Set DAO's display settings in DragonAge.ini (no args for help)
[group('maintenance')]
set-dao-settings *args:
    ./scripts/set-dao-settings.py {{ args }}
