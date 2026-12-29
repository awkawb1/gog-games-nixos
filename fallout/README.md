# Fallout series (GOG) on NixOS

This folder groups three GOG Fallout releases. Fallout 1 and 2 use their
native Community Edition engines with data extracted from GOG's Windows
installers; neither runs the original Windows executable or uses Wine.
Fallout 3 uses its GOG Windows release under Wine.

| Game | Launcher | Run |
| --- | --- | --- |
| [Fallout](fallout-1/README.md) | `fallout` | `nix run .#fallout` / `just fallout` |
| [Fallout 2](fallout-2/README.md) | `fallout-2` | `nix run .#fallout-2` / `just fallout-2` |
| [Fallout 3: Game of the Year Edition](fallout-3/README.md) | `fallout-3` | `nix run .#fallout-3` / `just fallout-3` |

All three use the standard `GOG_LOGIN_METHOD` login selection. See each game's
README for its GOG product ID, installer files, and local-installer variable.
On first launch, Fallout 1 and 2 seed `f1_res.ini` / `f2_res.ini` in fullscreen
at the detected display resolution (falling back to 1280×720), preserving any
existing settings. The `set-fallout-settings` and `set-fallout-2-settings`
commands display or edit each game's saved settings; see the individual READMEs
for examples.
