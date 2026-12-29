# Fallout 3: Game of the Year Edition (GOG) on NixOS

Runs GOG's Windows build through Wine. The launcher opens GOG's
`FalloutLauncher.exe`, which creates the game settings and starts
`Fallout3.exe`.

**Status: Nix package build passed; live installation/launch have not been verified.**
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

The first launch downloads and installs the game in a cached Wine layer. Game
settings and saves under `Documents/My Games/Fallout3` persist in
`~/.local/share/fallout-3/user-data`, independently of Nix rebuilds and store
GC.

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
- The package launches `FalloutLauncher.exe` so the game can create its INI
  files and expose its graphics settings.
- Saves and INI files are kept together under
  `~/.local/share/fallout-3/user-data`.
