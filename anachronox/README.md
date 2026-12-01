# Anachronox (GOG) on NixOS

A Nix flake that runs the GOG, DRM-free build of Anachronox (2001, Ion
Storm) through Wine, using erosanix's `mkWindowsAppNoCC` - the same
pattern as `dragon-age-origin`. The game's files are **not** vendored
or fetched during `nix build` - they're downloaded with
`lgogdownloader` the first time you actually run it, and that install
is cached outside the Nix store (in `$HOME/.cache/mkWindowsApp`) so it
persists across rebuilds and garbage collections.

**Status: unverified.** This package was written from Lutris's
community Wine install script for this game, not from a real install.

## Usage

Run from the repo root (this game is one package in the repo's single flake):

```
nix run .#anachronox
# or: just anachronox
```

The first run checks whether `lgogdownloader` has a GOG session; if
not, it logs in first. It then downloads the installer, installs it
under Wine, and launches the game. Subsequent runs reuse the cached
Wine install and just launch it.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#anachronox
```

If you already have the installer file from a prior manual download
(`setup_anachronox*.exe`), point the install at it instead of fetching
again:

```
ANACHRONOX_INSTALLER_DIR=/path/to/installer/file nix run .#anachronox
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just anachronox` instead, a `.env` file is
required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning the game on GOG.
- Installed with `/silent /nogui`, not the `/VERYSILENT
  /SUPPRESSMSGBOXES` Inno Setup switches used for `dragon-age-origin`
  and `rollercoaster-tycoon-3` - Lutris's community install script for
  this game uses those flags instead, since this GOG release predates
  GOG's later standardization on Inno Setup (it's an older, different
  installer technology). Not independently verified.
- No `winetricks` dependencies or DXVK/Vulkan config - Lutris's script
  doesn't call for any, and this is an id Tech 2 (Quake II engine)
  title that predates widespread Direct3D use, so DXVK likely
  wouldn't apply anyway.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- Save persistence (`fileMap`) isn't wired up yet - unlike
  `dragon-age-origin`, where saves survive in
  `~/.local/share/dragon-age-origins/saves`. Where this engine actually
  writes saves/settings hasn't been checked against a real install.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.

If you hit install or runtime issues, the installer-flag mismatch above
is the most likely cause - worth checking first.
