# Fallout 3: Game of the Year Edition (GOG) on NixOS

Runs GOG's Windows build through Wine. The launcher opens GOG's
`FalloutLauncher.exe`, which creates the game settings and starts
`Fallout3.exe`.

**Status: verified live (installation, gameplay, and save/config persistence).**
GOG product ID `1454315831` (`fallout_3_game_of_the_year_edition_game`) is
currently delisted from the public store. GOG's product API still marks it as
installable, but you need an existing entitlement in your account to download
the files. The English 1.7.0.3 installer is
`setup_fallout_3_1.7.0.3_(12034).exe` plus its `-1.bin` and `-2.bin` parts
(about 7.6 GiB total).

## Usage

From the repository root:

```sh
nix run .#fallout-3
# or: just fallout-3
```

The first launch downloads (or reads from `FALLOUT_3_INSTALLER_DIR`) and
extracts the game with `innoextract --gog` into a cached Wine layer, then
applies the bundled MSVC 2005 / DirectX Jun2010 redistributables and GOG's
`Installed Path` registry key. Game settings and saves under
`Documents/My Games/Fallout3` persist in `~/.local/share/fallout-3/user-data`,
and plugin/DLC load order (`AppData/Local/Fallout3`) persists in
`~/.local/share/fallout-3/local-appdata`, independently of Nix rebuilds and
store GC.

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA. Use
the system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#fallout-3
```

To use installer files you already downloaded, point
`FALLOUT_3_INSTALLER_DIR` at the directory containing the `.exe` and both
`.bin` parts:

```sh
FALLOUT_3_INSTALLER_DIR=/path/to/fallout-3-installers nix run .#fallout-3
```

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file.

## Notes

- The package uses GOG's Windows installer only (`--platform windows`); the
  installer is not fetched during `nix build`.
- The installer is unpacked with `innoextract --gog` instead of running GOG's
  Inno Setup 5.5.7 wizard under Wine (which aborts in `/VERYSILENT` mode and
  bundles an unnecessary `.NET 3.5` / `dism` redistributable).
- The package launches `FalloutLauncher.exe` so the game can create its INI
  files and expose its graphics settings.
- `winAppRun` sets `WINEDLLOVERRIDES="...;winealsa.drv=d"` to avoid a Wine 11.0
  `mmdevapi`/MIDI deadlock when Fallout 3 initializes DirectShow (`quartz`) for
  menu music; game audio continues to run through `winepulse.drv`.
- Saves and INI files persist under `~/.local/share/fallout-3/user-data`, and
  plugin/DLC load-order data (`plugins.txt`) persists under
  `~/.local/share/fallout-3/local-appdata`.
