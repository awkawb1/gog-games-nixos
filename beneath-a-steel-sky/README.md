# Beneath a Steel Sky (GOG) on NixOS

Runs Beneath a Steel Sky (1994, Revolution Software) natively through
[ScummVM](https://www.scummvm.org/), using the stock binary-cached
`scummvm` package pointed at data extracted from the GOG installer. No
Wine is involved.

**Status: verified (2026-12-18).** Verified through live gameplay on
Wayland: GOG download (`beneath_a_steel_sky`, product ID `1207658695`),
`innoextract` unpacking (`sky.dnr`, `sky.dsk`, `sky.cpt`), fullscreen
4:3 ScummVM launch (`sky:sky`, `v0.0372 CD/DOS`), cached data reuse, and
save persistence (`~/.local/share/scummvm/saves/SKY-VM.*`).

## Usage

The GOG installer isn't fetched or extracted during `nix build` - it's
downloaded with `lgogdownloader` the first time you run it, just like
`rct2` and `morrowind`. Run from the repo root (this game is one package
in the repo's single flake):

```
nix run .#beneath-a-steel-sky
# or: just beneath-a-steel-sky
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the Windows GOG installer, extracts
it with `innoextract` into `$HOME/.cache/beneath-a-steel-sky-data`, and
launches the game directly in ScummVM (`sky:sky`). Subsequent runs reuse
that extracted copy.

Extra arguments are forwarded to `scummvm` before the game ID (so they
override the default `scummvmArgs`), e.g.:

```
nix run .#beneath-a-steel-sky -- --no-fullscreen
nix run .#beneath-a-steel-sky -- --alt-intro
```

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#beneath-a-steel-sky
```

If you already have the Windows GOG installer from a prior manual
download (`setup_beneath_a_steel_sky*.exe`), point the install at it
instead of fetching again:

```
BENEATH_A_STEEL_SKY_INSTALLER_DIR=/path/to/installer/file nix run .#beneath-a-steel-sky
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just beneath-a-steel-sky` instead, a `.env`
file is required (even an empty/all-commented-out one) - see the root
README.

To force a re-extract (e.g. after a GOG update), remove
`$HOME/.cache/beneath-a-steel-sky-data`.

## Notes

- Launches fullscreen with 4:3 aspect-ratio correction by default
  (`scummvmArgs = [ "--fullscreen" "--aspect-ratio" ]`, matching the
  original 320×200 non-square-pixel DOS VGA display). Press `Alt+Enter`
  in-game to toggle fullscreen/windowed, press `F5` (or `Ctrl+F5`) for
  the in-game / ScummVM options menu, pass `--no-fullscreen` on the
  command line, or override `scummvmArgs` in `flake.nix`'s `callPackage`
  call for `beneath-a-steel-sky`.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Downloads only the Windows `.exe` installer (`--platform windows`,
  ~87 MiB) rather than also pulling GOG's separate Linux `.sh`
  installer (~100 MiB) — both bundle the exact same DOS game data files
  alongside an older copy of ScummVM.
- Saves, screenshots, and ScummVM config are managed by ScummVM itself
  under its standard XDG directories (`~/.local/share/scummvm/saves`,
  `~/.config/scummvm/scummvm.ini`).
- The wrapper binary is installed as `$out/bin/beneath-a-steel-sky`
  (rather than `$out/bin/scummvm`) so installing multiple ScummVM games
  into a profile doesn't collide or shadow the standalone `scummvm`
  binary.
