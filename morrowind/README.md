# The Elder Scrolls III: Morrowind - GOTY Edition (GOG) on NixOS

Runs Morrowind (base game + Tribunal + Bloodmoon) through
[OpenMW](https://openmw.org/), using the stock binary-cached `openmw`
package pointed at data extracted from the GOG installer.

**Status: confirmed working on a real install** - downloads, extracts,
loads all three master files, and reaches the main menu with working
UI/audio. Not yet played beyond the main menu (no actual gameplay
tested) - see "Known gaps" below.

## Usage

The GOG installer is DRM-free but not redistributable, so it isn't
fetched or extracted during `nix build` - it's downloaded with
`lgogdownloader` the first time you run it, just like `rct2`. Run from
the repo root (this game is one package in the repo's single flake):

```
nix run .#morrowind
# or: just morrowind
```

The first run checks whether `lgogdownloader` has a GOG session; if
not, it logs in first. It then downloads the installer, extracts it
with `innoextract` (with a progress bar) into
`$HOME/.cache/morrowind-data`, and launches the game. Subsequent runs
reuse that extracted copy.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#morrowind
```

If you already have the installer files from a prior manual download
(`setup_the_elder_scrolls_iii_morrowind*.exe` plus its `.bin` part, all
in one directory), point the install at them instead of fetching again:

```
MORROWIND_INSTALLER_DIR=/path/to/installer/files nix run .#morrowind
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root README).
If you're using `just morrowind` instead, a `.env` file is required
(even an empty/all-commented-out one) - see the root README.

To force a re-extract (e.g. after a GOG update), remove
`$HOME/.cache/morrowind-data`.

## Notes

- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Overriding `openmw`'s own derivation with the data path was avoided
  on purpose - it would change `openmw`'s hash and force a from-source
  rebuild instead of reusing the prebuilt cache.nixos.org binary.
  Instead this wraps the stock binary in a shell script that passes
  `--data-local` plus `--content` for each master file, same pattern
  as `rct2`'s `openrct2 --rct2-data-path` wrapper.
- `package.nix` takes a `useWine` argument (default `false`, the
  `innoextract` path above). Set to `true` to install by actually
  running the real installer under Wine instead (erosanix's
  `mkWindowsAppNoCC`, same pattern as `dao`/`rct3`/`anachronox`) -
  `innoextract` only unpacks files, skipping any `[Registry]`/`[Run]`
  installer script logic, so this is here as a fallback in case that
  ever turns out to matter. OpenMW still runs natively either way;
  Wine is only ever used to produce the data files. To enable it,
  edit `flake.nix`'s `callPackage` call for `morrowind` to add
  `useWine = true;`. **Unverified** - never run for real, so the
  installed directory name is unknown (searches for `Morrowind.esm`
  rather than assuming a fixed path, same as the `innoextract` path).
- Saves, screenshots, and config are managed by OpenMW itself under
  its own XDG dirs (`~/.config/openmw`, `~/.local/share/openmw`) - no
  `fileMap`-style persistence needed here, unlike the Wine-based games.

## Known gaps

GOG product id `1435828767`, gamename
`the_elder_scrolls_iii_morrowind_goty_edition_game` - confirmed
working via a real `lgogdownloader --download` run.

`innoextract` reproduces the installer's `{app}` layout under a `Data
Files` subdirectory (confirmed) - `package.nix` still searches for
`Morrowind.esm` under the extracted tree rather than hardcoding that
path, since it's cheap insurance against a future installer update
changing it. `Tribunal.esm`/`Bloodmoon.esm` and their matching `.bsa`
archives are confirmed present alongside it.

`--fallback-archive` is required - OpenMW does **not** auto-scan
`--data-local` for `.bsa` archives; its default value is the literal
string `"fallback-archive"` (not a real file), so without this flag
every texture/icon that lives inside the BSAs (not as a loose file)
silently fails to load even though the archive sits right there and
genuinely contains it (confirmed with `bsatool list`). `package.nix`
passes `--fallback-archive=Morrowind.bsa` (and the two expansions)
explicitly.

Not yet tested: actually starting a new game and playing beyond the
main menu, and whether saves/screenshots land where expected under
OpenMW's own XDG dirs.
