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

# The Elder Scrolls III: Morrowind - GOTY Edition
[group('games')]
morrowind:
    nix run .#morrowind

# Rayman Origins
[group('games')]
rayman-origins:
    nix run .#rayman-origins

# Army Men
[group('games')]
army-men:
    nix run .#army-men

# Beneath a Steel Sky
[group('games')]
beneath-a-steel-sky:
    nix run .#beneath-a-steel-sky

# BioShock (original, not Remastered)
[group('games')]
bioshock:
    nix run .#bioshock

# BioShock 2
[group('games')]
bioshock-2:
    nix run .#bioshock-2

# Call of Cthulhu: Dark Corners of the Earth
[group('games')]
call-of-cthulhu-dark-corners-of-the-earth:
    nix run .#call-of-cthulhu-dark-corners-of-the-earth

# Carmageddon TDR 2000
[group('games')]
carmageddon-tdr-2000:
    nix run .#carmageddon-tdr-2000

# Day of the Tentacle Remastered
[group('games')]
day-of-the-tentacle-remastered:
    nix run .#day-of-the-tentacle-remastered

# Deus Ex: Game of the Year Edition
[group('games')]
deus-ex:
    nix run .#deus-ex

# Deus Ex: Revision
[group('games')]
deus-ex-revision:
    nix run .#deus-ex-revision

# Dex
[group('games')]
dex:
    nix run .#dex

# DISTRAINT: Deluxe Edition
[group('games')]
distraint:
    nix run .#distraint

# Dragonsphere
[group('games')]
dragonsphere:
    nix run .#dragonsphere

# Dungeons 2
[group('games')]
dungeons-2:
    nix run .#dungeons-2

# Eschalon: Book I
[group('games')]
eschalon-book-i:
    nix run .#eschalon-book-i

# Fallout (GOG, via Fallout Community Edition)
[group('games')]
fallout:
    nix run .#fallout

# Fallout 2 (GOG, via Fallout 2 Community Edition)
[group('games')]
fallout-2:
    nix run .#fallout-2

# Fallout 3: Game of the Year Edition (GOG, via Wine)
[group('games')]
fallout-3:
    nix run .#fallout-3

# Run any game, logged to <game>.log (gitignored) - pass WINEDEBUG to trace wine
[group('games')]
debug game winedebug="":
    WINEDEBUG="{{winedebug}}" nix run ".#{{game}}" 2>&1 | tee "{{game}}.log"

# Clean up orphaned wine/unionfs state from interrupted runs (pass -n to dry-run)
[group('maintenance')]
cleanup *args:
    ./scripts/cleanup-failed-runs.sh {{ args }}

# Remove cached mkWindowsApp Wine layers not used by any current package (pass -n to dry-run)
[group('maintenance')]
clean-layers *args:
    ./scripts/clean-unused-layers.sh {{ args }}

# Set DAO's display settings in DragonAge.ini (no args for help)
[group('maintenance')]
set-dao-settings *args:
    nix shell .#dao -c set-dao-settings {{ args }}

# Set Anachronox's cvars in its settings.cfg files (no args for help)
[group('maintenance')]
set-anachronox-settings *args:
    nix shell .#anachronox -c set-anachronox-settings {{ args }}

# Set Call of Cthulhu: DCoTE's display settings in settings-user.reg (no args for help)
[group('maintenance')]
set-call-of-cthulhu-dark-corners-of-the-earth-settings *args:
    nix shell .#call-of-cthulhu-dark-corners-of-the-earth -c set-call-of-cthulhu-dark-corners-of-the-earth-settings {{ args }}

# View/update Fallout Community Edition settings (--view displays both config files)
[group('maintenance')]
set-fallout-settings *args:
    nix shell .#fallout -c set-fallout-settings {{ args }}

# View/update Fallout 2 Community Edition settings (--view displays both config files)
[group('maintenance')]
set-fallout-2-settings *args:
    nix shell .#fallout-2 -c set-fallout-2-settings {{ args }}
