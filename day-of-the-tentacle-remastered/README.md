# Day of the Tentacle Remastered (GOG) on NixOS

Runs the native Linux GOG build of Day of the Tentacle Remastered (2016,
Double Fine Productions) inside a lightweight 32-bit FHS environment
(`buildFHSEnv`). No Wine is involved.

**Status: verified (2026-12-21).** Verified on Wayland (COSMIC via
XWayland): GOG Linux download (`day_of_the_tentacle_remastered`,
product ID `1456922969`, `gog_day_of_the_tentacle_remastered_2.1.0.2.sh`),
`bsdtar` extraction into `~/.cache/day-of-the-tentacle-remastered-data`,
32-bit `buildFHSEnv` launch with graphics, audio, and input working,
native config/save writes (`~/.local/share/doublefine/dott/settings.rc`
and `savedata/global.gsv`), and clean exit.

## Usage

The GOG Linux installer isn't fetched or extracted during `nix build` -
it's downloaded with `lgogdownloader` the first time you run it. Run
from the repo root (this game is one package in the repo's single
flake):

```
nix run .#day-of-the-tentacle-remastered
# or: just day-of-the-tentacle-remastered
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the Linux GOG installer
(`gog_day_of_the_tentacle_remastered_2.1.0.2.sh`, ~2.15 GiB), unpacks
`data/noarch` with `bsdtar` into
`$HOME/.cache/day-of-the-tentacle-remastered-data`, and launches the
native 32-bit `Dott` binary inside `buildFHSEnv`. Subsequent runs reuse
that extracted copy.

Extra arguments are forwarded directly to `./Dott` (after any default
`dottArgs`), e.g.:

```
nix run .#day-of-the-tentacle-remastered -- --log
nix run .#day-of-the-tentacle-remastered -- --list-audio-devices
nix run .#day-of-the-tentacle-remastered -- --audio-device 0
```

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#day-of-the-tentacle-remastered
```

If you already have the Linux GOG installer from a prior manual download
(`gog_day_of_the_tentacle_remastered_*.sh`), point the launcher at its
directory instead of fetching again:

```
DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR=/path/to/installer/file nix run .#day-of-the-tentacle-remastered
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just day-of-the-tentacle-remastered` instead,
a `.env` file is required (even an empty/all-commented-out one) - see
the root README.

To force a re-extract (e.g. after a GOG update), remove
`$HOME/.cache/day-of-the-tentacle-remastered-data`.

## Notes

- Requires owning the game on GOG (product ID `1456922969`).
- **32-bit native binary in `buildFHSEnv`**: GOG's Linux build ships a
  32-bit x86 (`i386`) `Dott` executable and bundled 32-bit
  `libfmod.so.8` (`$ORIGIN/lib`). Running it in `buildFHSEnv` keeps the
  extracted files in `~/.cache/day-of-the-tentacle-remastered-data`
  completely untouched (no `patchelf` store paths baked into the cache)
  while exposing `/lib/ld-linux.so.2`, `/run/opengl-driver-32`, and the
  32-bit X11, PulseAudio/ALSA, and libudev libraries `Dott` loads at
  runtime.
- **Wayland**: `Dott`'s statically linked 2016 SDL2 uses X11, so on a
  Wayland session it runs through XWayland.
- **Audio device selection**: if the game picks the wrong audio output,
  run with `--list-audio-devices` (logs to
  `~/.local/share/doublefine/dott/dottlog`) and either pass
  `--audio-device N` or set `DOTT_AUDIO_DEVICE=N`.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Saves, settings, and `--log` output (`dottlog`) are managed natively
  by the game under `${XDG_DATA_HOME:-~/.local/share}/doublefine/dott/`
  (saves in `savedata/`).
