# Fallout 2 (GOG) on NixOS

Runs Fallout 2 (1998, Black Isle Studios) natively using nixpkgs'
[Fallout 2 Community Edition](https://github.com/alexbatalov/fallout2-ce)
(`fallout2-ce`) engine. The original GOG Windows executable is not run,
and Wine is not involved. The GOG data files are extracted on first
launch.
See the [Fallout series README](../README.md) for Fallout 1 as well.

**Status: GOG installer and data layout inspected; package build and
gameplay not yet verified.** GOG product ID `1440151285` (`fallout_2_game`)
ships the English `1.02 GOG v1` Windows installer
`setup_fallout_2_1.02_gog_v1_(77792).exe` plus
`setup_fallout_2_1.02_gog_v1_(77792)-1.bin`.

## Usage

From the repository root:

```sh
nix run .#fallout-2
# or: just fallout-2
```

The first launch downloads the Windows installer, extracts its game
assets, and runs Fallout 2 Community Edition. Game assets, config, and
saves (`data/SAVEGAME/`) are kept under `~/.local/share/fallout2-ce`;
they remain available across Nix rebuilds and store GC.

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
Use the system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#fallout-2
```

To use installer files you already downloaded, point
`FALLOUT_2_INSTALLER_DIR` at the directory containing both the `.exe`
and `.bin`:

```sh
FALLOUT_2_INSTALLER_DIR=/path/to/fallout-2-installers nix run .#fallout-2
```

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file.

## View and edit settings

After the first launch, view both Fallout 2 CE config files with `--view`
(`--help` is shown if you run the command without arguments):

```sh
just set-fallout-2-settings --view
```

Set display values in `f2_res.ini` (the default edit target):

```sh
just set-fallout-2-settings SCR_WIDTH=1280 SCR_HEIGHT=720 WINDOWED=1
just set-fallout-2-settings MAIN.SCALE_2X=1
```

`SCR_WIDTH` and `SCR_HEIGHT` are pixel dimensions; `WINDOWED=1` enables
windowed mode and `WINDOWED=0` enables fullscreen. See the
[Fallout 2 CE configuration guide](https://github.com/alexbatalov/fallout2-ce#configuration).
`SCALE_2X=1` doubles gameplay graphics; use at least 1280×960 output resolution.
It does not upscale intro movies; CE's movie scaling options are not implemented
([upstream issue](https://github.com/alexbatalov/fallout1-ce/issues/15)).

Use `--file fallout2.cfg` to view or edit the game config instead. Settings
are updated in place, with the previous file saved as a `.bak` beside it. To
target a section explicitly, use `SECTION.KEY=VALUE`; this also adds a key if
it is not already present in that section.

## Notes

- Requires owning Fallout 2 on GOG (product ID `1440151285`).
- The package uses GOG's Windows installer only (`--platform windows`);
  the installer is not fetched during `nix build`.
- Fallout 2 Community Edition requires `master.dat`, `critter.dat`,
  `data/`, and `sound/music/` (and also loads GOG's `patch000.dat` and
  `f2_res.dat` automatically when present). Unused Windows DirectX / .NET
  redistributables (`__redist/`) are removed after extraction.
- A first-run `fallout2.cfg` is created only when absent (GOG's installer
  places its stock config under `__support/app/fallout2.cfg` rather than
  the install root). Existing configs are preserved.
- A first-run `f2_res.ini` defaults to fullscreen (`WINDOWED=0`) at the
  detected display resolution (via `wayland-info` on Wayland or `xrandr` on
  X11, falling back to 1280×720 if detection fails). Use
  `just set-fallout-2-settings` or edit `~/.local/share/fallout2-ce/f2_res.ini`
  (e.g. `WINDOWED=1`, `SCR_WIDTH`, `SCR_HEIGHT`, `SCALE_2X=1`) to switch to
  windowed mode, change resolution, or enable scaling; existing display
  settings are preserved.
- Saves are stored by Fallout 2 Community Edition under
  `~/.local/share/fallout2-ce/data/SAVEGAME/`.
