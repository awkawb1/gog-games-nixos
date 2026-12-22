# Deus Ex: Revision (GOG) on NixOS

Runs the GOG build of Deus Ex: Revision (official free GOG DLC for
Deus Ex: Game of the Year Edition) through Wine, using erosanix's
`mkWindowsAppNoCC`. For the original unmodded GOTY edition, see
[../goty/README.md](../goty/README.md) (or [../README.md](../README.md)
for how the two packages relate).

The game's files are **not** vendored or fetched during `nix build` -
they're downloaded with `lgogdownloader` the first time you actually run
it, and that install is cached outside the Nix store (in
`$HOME/.cache/mkWindowsApp`) so it persists across rebuilds and garbage
collections.

**Status: verified (2026-12-22).** Verified through live gameplay on
Wayland (COSMIC via XWayland): silent Inno Setup install of GOTY +
Revision DLC, `D3D9Drv.D3D9RenderDevice` (DXVK) at `1920x1080`,
OpenAL audio (`ALAudio.ALAudioSubsystem`), save persistence
(`~/.local/share/deus-ex-revision/save/Save*/*.dxs`) and config
persistence (`Revision.ini`/`RevisionUser.ini`), and clean exit.

## Usage

Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#deus-ex-revision
# or: just deus-ex-revision
```

The first run checks whether `lgogdownloader` has a GOG session; if not,
it logs in first. It then downloads both the base GOTY installer
(`setup_deus_ex_goty*.exe`, ~525 MiB) and the Revision DLC installer
(`setup_deus_ex_revision*.exe` + `-1.bin`, ~3.29 GiB), installs both
silently under Wine, and launches `Revision/System/Revision.exe`.
Subsequent runs reuse the cached Wine install.

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
To log in via your system browser instead:

```
GOG_LOGIN_METHOD=browser nix run .#deus-ex-revision
```

If you already have the installers from a prior manual download, point
`DEUS_EX_REVISION_INSTALLER_DIR` at a directory containing both the
Revision installer (`setup_deus_ex_revision*.exe` + `-1.bin`) and the
base GOTY installer (`setup_deus_ex_goty*.exe`) - or keep the base
installer in `DEUS_EX_INSTALLER_DIR`:

```
DEUS_EX_REVISION_INSTALLER_DIR=/path/to/installer/files nix run .#deus-ex-revision
```

These are read as plain environment variables - copy the repo root's
`.env.example` to `.env` and `source .env` before `nix run` for them to
apply, or set up [direnv](https://direnv.net/) (see the repo root
README). If you're using `just deus-ex-revision` instead, a `.env` file
is required (even an empty/all-commented-out one) - see the root README.

## Notes

- Requires owning Deus Ex GOTY Edition (`1207658995`) AND having claimed
  the free **Deus Ex Revision Mod** DLC (`1525634891`) on your GOG
  account.
- **Renderer, audio & resolution**: Revision defaults to Direct3D 9
  (`D3D9Drv.D3D9RenderDevice` in `RevisionDefault.ini`), so
  `enableVulkan` defaults to `true` (DXVK). On first install,
  `package.nix` pre-seeds `Revision.ini` with `FirstRun=1100` (so the
  first-run wizard doesn't override `D3D9Drv` or `ALAudio`) and switches
  `AudioDevice` from `RGalaxy.GalaxyAudioSubsystem` to Revision's
  bundled OpenAL driver (`ALAudio.ALAudioSubsystem`), because
  `RGalaxy.dll` deadlocks on launch under Wine 11.0. While
  `Revision.ini` still holds the `1024x768` default, `winAppRun`
  automatically bumps `FullscreenViewportX`/`FullscreenViewportY` to
  your `xrandr`-detected desktop resolution so it fills the screen
  instead of rendering in a corner; any resolution you choose in-game
  later is preserved. Revision also bundles an updated `OpenGLDrv.dll`.
  Override `enableVulkan = false;` in `flake.nix`'s `callPackage` call
  for `deus-ex-revision` to fall back to Wine's `wined3d`.
- **Silent install (`cliInstall = true`)**: runs both Inno Setup
  installers with `/SP- /SUPPRESSMSGBOXES /VERYSILENT`. Set
  `cliInstall = false;` in `flake.nix` to click through the wizards by
  hand.
- Runs under [GameMode](https://github.com/FeralInteractive/gamemode)
  (`gamemoderun`) for better CPU/GPU performance while playing.
- `graphicsDriver` defaults to `"auto"` (X11/XWayland). Override in
  `flake.nix`'s `callPackage` call if you want to test Wine's native
  Wayland driver (`graphicsDriver = "prefer-wayland";`).
- **Saves and settings persistence** (via `fileMap`):
  - Saves map to `~/.local/share/deus-ex-revision/{save,biomod-save,shifter-save,hr-save,vanilla-save}`.
  - Settings (`Revision/System/Revision.ini`, `RevisionUser.ini`) map to
    `~/.local/share/deus-ex-revision/config/`. Delete either file to
    reset it from the installed defaults on the next run.
- To nuke a broken install and reinstall from scratch:
  `rm -rf ~/.cache/mkWindowsApp`.
- If a run gets killed or crashes mid-install/mid-run, its wine
  processes and FUSE mount can be left running in the background. Run
  `just cleanup` (or `scripts/cleanup-failed-runs.sh` at the repo root)
  to find and tear down anything orphaned.
