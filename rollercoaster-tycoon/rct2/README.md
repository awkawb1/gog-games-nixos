# RollerCoaster Tycoon 2: Triple Thrill Pack (GOG) on NixOS

Runs RCT2 (base game + Wacky Worlds + Time Twister) through
[OpenRCT2](https://openrct2.org/), using the stock binary-cached
`openrct2` package pointed at data extracted from the GOG installer.

## Usage

The GOG installer is DRM-free but not redistributable, so it isn't
fetched or extracted during `nix build` - it's downloaded with
`lgogdownloader` the first time you run it, just like
`dragon-age-origins`. Run from the repo root (this game is one package in
the repo's single flake):

```
nix run .#rct2
# or: just rct2
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the installer, extracts it with
`innoextract` (with a progress bar) into `$HOME/.cache/rct2-data`, and
launches the game. Subsequent runs reuse that extracted copy.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#rct2
```

If you already have the installer files from a prior manual download
(`setup_rollercoaster_tycoon_2*.exe` plus its `.bin` part, all in one
directory), point the install at them instead of fetching again:

```
RCT2_INSTALLER_DIR=/path/to/installer/files nix run .#rct2
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root README).
If you're using `just rct2` instead, a `.env` file is required (even an
empty/all-commented-out one) - see the root README.

To force a re-extract (e.g. after a GOG update), remove
`$HOME/.cache/rct2-data`.

## Notes

- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Overriding `openrct2`'s own derivation with the RCT2 data path was
  avoided on purpose - it would change `openrct2`'s hash and force a
  from-source rebuild instead of reusing the prebuilt cache.nixos.org
  binary. Instead this wraps the stock binary in a shell script that
  passes `--rct2-data-path`.
- `package.nix` takes a `useWine` argument (default `false`, the
  `innoextract` path above). Set to `true` to install by actually
  running the real installer under Wine instead (erosanix's
  `mkWindowsAppNoCC`, same pattern as `dao`/`rct3`/`anachronox`) -
  `innoextract` only unpacks files, skipping any `[Registry]`/`[Run]`
  installer script logic, so this is here as a fallback in case that
  ever turns out to matter for this installer. OpenRCT2 still runs
  natively either way; Wine is only ever used to produce the data
  files. To enable it, edit `flake.nix`'s `callPackage` call for
  `rct2` to add `useWine = true;`. **Unverified** - never run for
  real, so the installed directory name is unknown (searches for
  `rct2.exe` rather than assuming a fixed path).
