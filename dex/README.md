# Dex (GOG) on NixOS

Runs the native Linux GOG build of Dex (2015, Dreadlocks Ltd) inside a
lightweight 32-bit/64-bit FHS environment (`buildFHSEnv`). No Wine is
involved.

**Status: verified (2026-12-22).** Verified on Wayland (COSMIC via
XWayland): GOG Linux download (`dex`, product ID `1929434313`,
`dex_en_6_0_0_0_build_5553_17130.sh`), `bsdtar` extraction into
`~/.cache/dex-data`, 32-bit `buildFHSEnv` launch at `1920x1080`,
native Unity prefs/log persistence
(`~/.config/unity3d/Dreadlocks Ltd/Dex/{prefs,Player.log}`), and clean
exit.

## Usage

The GOG Linux installer isn't fetched or extracted during `nix build` -
it's downloaded with `lgogdownloader` the first time you run it. Run
from the repo root (this game is one package in the repo's single
flake):

```
nix run .#dex
# or: just dex
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads the Linux GOG installer
(`dex_en_6_0_0_0_build_5553_17130.sh`, ~2.02 GiB), unpacks
`data/noarch` with `bsdtar` into `$HOME/.cache/dex-data`, and launches
the native 32-bit `Dex.x86` Unity binary inside `buildFHSEnv`.
Subsequent runs reuse that extracted copy.

Pass `--config` (or `-t`) to launch GOG's bundled gamepad configuration
tool (`GamepadConfigTool.x86_64`); any other extra arguments are
forwarded directly to `./Dex.x86` (standard Unity CLI flags), e.g.:

```
nix run .#dex -- --config
nix run .#dex -- -screen-fullscreen 0 -screen-width 1280 -screen-height 720
```

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#dex
```

If you already have the Linux GOG installer from a prior manual download
(`dex_en_*.sh`), point the launcher at its directory instead of fetching
again:

```
DEX_INSTALLER_DIR=/path/to/installer/file nix run .#dex
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just dex` instead, a `.env` file is required
(even an empty/all-commented-out one) - see the root README.

To force a re-extract (e.g. after a GOG update), remove
`$HOME/.cache/dex-data`.

## Notes

- Requires owning the game on GOG (product ID `1929434313`).
- **32-bit Unity binary in `buildFHSEnv`**: GOG's Linux build ships a
  32-bit x86 (`i386`) `Dex.x86` binary (plus a 64-bit
  `GamepadConfigTool.x86_64`). Running it inside a `multiArch`
  `buildFHSEnv` keeps `~/.cache/dex-data` unpatched across Nix store GC
  while exposing `/lib/ld-linux.so.2`, `/run/opengl-driver-32`, and the
  32-bit OpenGL, X11, PulseAudio/ALSA, and libudev libraries. Unity's
  optional GTK2 `ScreenSelector.so` pre-launch popup is omitted (`gtk2`
  is marked broken in nixpkgs), so the game launches directly.
- **Wayland**: Unity's X11 backend runs through XWayland on a Wayland
  session.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Saves, settings, and Unity logs (`Player.log`) are managed natively by
  Unity under `~/.config/unity3d/Dreadlocks Ltd/Dex/`.
