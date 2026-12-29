# Fallout series (GOG) on NixOS

This folder groups Fallout 1 and Fallout 2 from GOG. Both use their native
Community Edition engines with the original game data extracted from the
Windows installers; neither launcher runs the original Windows executable or
uses Wine.

| Game | Launcher | Run |
| --- | --- | --- |
| [Fallout](fallout-1/README.md) | `fallout` | `nix run .#fallout` / `just fallout` |
| [Fallout 2](fallout-2/README.md) | `fallout-2` | `nix run .#fallout-2` / `just fallout-2` |

Both use the standard `GOG_LOGIN_METHOD` login selection. See each game's
README for its GOG product ID, installer files, and local-installer variable.
On first launch, Fallout 1 and 2 seed `f1_res.ini` / `f2_res.ini` in fullscreen
at the detected display resolution (falling back to 1280×720), preserving any
existing settings. The `set-fallout-settings` and `set-fallout-2-settings`
commands display or edit each game's saved settings; see the individual READMEs
for examples.
