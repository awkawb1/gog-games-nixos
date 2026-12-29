# Fallout (GOG) on NixOS

Runs the original 1997 Fallout using nixpkgs' native Fallout Community
Edition engine. The original GOG Windows executable is not run, and Wine is
not involved. The GOG data files are extracted on first launch.
See the [Fallout series README](../README.md) for Fallout 2 as well.

**Status: package built and GOG data extraction/launch smoke-tested in Xvfb
(2026-12-28); gameplay, audio, and input are unverified.** GOG product ID
`1440148836` is the legacy standalone Fallout product (`fallout_game`),
distinct from the newer GOG Fallout product. Its English 1.2 installer is
`setup_fallout_1.2_(27130).exe` plus `setup_fallout_1.2_(27130)-1.bin`.

## Usage

From the repository root:

```sh
nix run .#fallout
# or: just fallout
```

The first launch downloads the Windows installer, extracts its GOG data
archive, and runs Fallout Community Edition. Game assets, config, and saves
are kept under `~/.local/share/fallout-ce`; they remain available across Nix
rebuilds and store GC.

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA. Use
the system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#fallout
```

To use installer files you already downloaded, point `FALLOUT_INSTALLER_DIR`
at the directory containing both the `.exe` and `.bin`:

```sh
FALLOUT_INSTALLER_DIR=/path/to/fallout-installers nix run .#fallout
```

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file.

## View and edit settings

After the first launch, view both Fallout CE config files with `--view`
(`--help` is shown if you run the command without arguments):

```sh
just set-fallout-settings --view
```

Set display values in `f1_res.ini` (the default edit target):

```sh
just set-fallout-settings SCR_WIDTH=1280 SCR_HEIGHT=720 WINDOWED=1
just set-fallout-settings MAIN.SCALE_2X=1
```

`SCR_WIDTH` and `SCR_HEIGHT` are pixel dimensions; `WINDOWED=1` enables
windowed mode and `WINDOWED=0` enables fullscreen. These are the settings
documented in the
[Fallout CE configuration guide](https://github.com/alexbatalov/fallout1-ce#configuration).
`SCALE_2X=1` doubles gameplay graphics; use at least 1280×960 output resolution.
It does not upscale intro movies; CE's movie scaling options are not implemented
([upstream issue](https://github.com/alexbatalov/fallout1-ce/issues/15)).

Use `--file fallout.cfg` to view or edit the game config instead. Settings are
updated in place, with the previous file saved as a `.bak` beside it. To target
a section explicitly, use `SECTION.KEY=VALUE`.

## Notes

- Requires owning the legacy Fallout product on GOG (product ID `1440148836`).
- The package uses GOG's Windows installer only (`--platform windows`); the
  installer is not fetched during `nix build`.
- Fallout Community Edition needs `MASTER.DAT`, `CRITTER.DAT`, and `DATA/`.
  The GOG installer stores these in its additional GOG archive, so extraction
  uses `innoextract --gog`.
- A case-correct `fallout.cfg` is created only when one is absent. It points
  the engine at GOG's uppercase data files and keeps saves under the persistent
  data directory. Existing configs are preserved.
- A first-run `f1_res.ini` defaults to fullscreen (`WINDOWED=0`) at the
  detected display resolution (via `wayland-info` on Wayland or `xrandr` on
  X11, falling back to 1280×720 if detection fails). Use
  `just set-fallout-settings` or edit `~/.local/share/fallout-ce/f1_res.ini`
  to switch to windowed mode (`WINDOWED=1`), change resolution, or enable
  `SCALE_2X`; existing display settings are preserved.
