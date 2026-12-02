# memory.md

Working notes for this repo - decisions, known bugs, and open
questions that don't belong in `CLAUDE.md` (stable architecture) or a
game's own `README.md` (user-facing usage). Update this as things are
learned or resolved; prune entries once they're no longer relevant.

## GOG product IDs

- Dragon Age: Origins - Ultimate Edition: gamename `dragon_age_origins`
- RollerCoaster Tycoon 2: Triple Thrill Pack: product id `1207658957`,
  gamename `rollercoaster_tycoon_2` (NOT `..._triple_thrill_pack` -
  that suffix only appears in the installer filename, confirmed via
  `lgogdownloader --list=details`)
- RollerCoaster Tycoon 3: Complete Edition: product id `1207659032`,
  gamename `rollercoaster_tycoon_3`
- Anachronox: product id `1207659012`, gamename `anachronox` - single
  installer file, no DLC/expansions.

## Known bugs fixed

- **RCT2 wrong gamename**: `package.nix` originally used
  `rollercoaster_tycoon_2_triple_thrill_pack` as the lgogdownloader
  gamename - wrong, caused download failures. Fixed to
  `rollercoaster_tycoon_2`.
- **DAOriginsLauncher.exe hangs on exit**: clicking Exit in the GUI
  launcher leaves `DAOriginsLauncher.exe` running at ~100% CPU
  indefinitely. Root cause: a Wine `mmdevapi` MIDI-device-notification
  thread (spun up alongside a `quartz`/DirectShow audio or video graph)
  doesn't get torn down when the window closes - a Wine bug, not
  something fixable from `package.nix`. `winetricks quartz` would NOT
  fix this (quartz re-registers DirectShow filters for playback
  correctness; the hang is in the lower-level `mmdevapi` code path).
  Worked around by skipping the launcher entirely: `winAppRun` now
  execs `bin_ship/DAOrigins.exe` directly, which also skips
  `DAUpdater.exe`'s phone-home check. DLC/addins are still expected to
  work since DAO's engine reads `Addins/` manifests directly regardless
  of entry point (standard community Wine workaround, not just a guess
  for this repo). Independently confirmed by `./play.it`'s DAO script
  (git.dotslashplay.it/games-rpg, `play-dragon-age-origins.sh`), which
  uses the exact same `APP_MAIN_EXE='bin_ship/DAOrigins.exe'` and
  `APP_CONFIG_EXE='bin_ship/DAOriginsConfig.exe'` - an unrelated project
  landing on the same answer.

  That script also does things differently worth knowing about even
  though neither applies here: it runs PhysX from the game's own
  bundled installer (`physx/PhysX_9.09.0408_SystemSoftware.exe`) rather
  than `winetricks -q physx` - a different source for the same runtime,
  not evidence ours is wrong (ours has worked in every successful run).
  And it extracts files directly via `innoextract --gog` instead of
  running the real installer under Wine, which is why it separately
  copies a "settings" folder to unlock expansions - that's it
  compensating for its own extraction method skipping the installer's
  `[Registry]`/`[Run]` logic, not a general DAO requirement; doesn't
  apply to us since we run the real installer. It has no DXVK,
  resolution, fullscreen/windowed, or GPU-specific settings at all, so
  it didn't help with the Enlightenment DXVK/DRI3 crash below.
- **RCT3 hangs at "Collecting Resources"**: the original 2004 engine has
  a resource-loading thread-pool race that locks up on systems with more
  than ~2 logical cores - a bug in the game itself, not Wine, that
  affects native Windows on modern multi-core machines too. Worked
  around with `taskset -c 0,1` in `winAppRun`, the Linux equivalent of
  Windows' "Set Affinity" workaround. If it still hangs, try narrowing
  to a single core (`taskset -c 0`).
- **DAO crashes on in-game resolution change under wined3d**: log showed
  `wined3d_swapchain_resize_buffers Something's still holding back
  buffer 0` right at the crash - a known class of `wined3d` OpenGL
  backend bug (buffer-resize-on-device-reset), not fixable from
  `package.nix`. Hit after someone set `useVulkan = false` for
  `dragon-age-origins` in `flake.nix`, forcing `wined3d`/OpenGL instead
  of the package's default DXVK. Also saw `libEGL: failed to create
  dri2 screen` on an NVIDIA GPU (`10de:134e`), suggesting the GL/EGL
  path was already degraded on that system independent of this bug.
  Fixed by reverting to the default `useVulkan = true` (DXVK) - its
  Vulkan-based device-reset handling doesn't share this bug and skips
  the Mesa GL/EGL path entirely. If `useVulkan = false` is ever set
  again, expect this to resurface.

## Environment quirks (not fixable from package.nix)

- **Wine mouse cursor offset under Wayland**: clicks land off-target
  (need to click slightly above-and-left of the visible cursor) in Wine
  app windows. The X11 window tree for these installs always includes a
  `Smithay X WM` window, confirming Wine runs through XWayland under a
  Smithay-based Wayland compositor (e.g. COSMIC) - this is a known class
  of XWayland bug where the compositor's display scale (fractional
  scaling, not exactly 100%) doesn't match 1:1 with what XWayland
  reports to Wine, so the drawn cursor drifts from the real click
  position. Not something `package.nix`/Wine config here can fix - it's
  a host compositor/XWayland issue. Things to try if it recurs: check
  whether display scale is exactly 100% (if not, that's almost
  certainly it), or force Wine's virtual desktop to a fixed resolution
  via `winecfg` → Graphics.

## Open / unverified

- **RCT3 executable name**: assumed `RCT3plus.exe` (falls back to
  `RCT3.exe`), based on general knowledge that Complete Edition bundles
  both expansions. Confirmed working enough to boot to a loading screen
  on a real install (which of the two wasn't checked) - gogdb.org's
  build manifest for product 1207659032 couldn't verify this directly
  (only covers asset depots, no `.exe` anywhere in them, since this GOG
  build ships as a classic monolithic Inno Setup installer rather than
  Galaxy depot content), so this had to wait on an actual run.
- **RCT3 save/settings location**: not wired up at all yet (no
  `fileMap`). Need to find where RCT3 actually writes saves after a
  real run and add persistence - see "Known gaps" in
  `rollercoaster-tycoon/rct3/README.md`.
- Neither gap can be resolved without someone actually running
  `rollercoaster-tycoon-3` to completion and reporting back what's
  there.
- **Anachronox install flags**: written entirely from Lutris's
  community install script (`/silent /nogui` instead of the Inno Setup
  `/VERYSILENT /SUPPRESSMSGBOXES` used for DAO/RCT3) - not run for real
  yet. If the installer hangs or doesn't actually go silent, this is
  the first thing to check; it may turn out to need the Inno Setup
  flags after all, or something else entirely.
- **Anachronox save/settings location**: not wired up (no `fileMap`),
  same gap as RCT3 - needs a real run to find where it writes saves.

## Workflow conventions

- **Always split commits into smaller logical ones** - one bug fix, one
  feature, one new tool, one doc file per commit, not everything
  accumulated in a session bundled together. When a single file has
  multiple interleaved concerns in nearby lines, reconstruct the
  intermediate state by editing forward from the last commit one
  concern at a time rather than committing it all at once.
- **Always keep README.md files updated alongside code changes** -
  every `package.nix`/script/justfile change that alters user-visible
  behavior (a new env var, a changed default, a new command, a new
  failure mode and its fix) should update the relevant README(s) - the
  game's own, the parent-folder README if one exists, and the root
  README if it affects shared conventions - in the same pass, not as a
  separate follow-up.

## Design decisions worth remembering

- All three games download via `lgogdownloader` by default now (not
  `requireFile`/`nix-store --add-fixed`, which RCT2 originally used) -
  consistent `<GAME>_INSTALLER_DIR` sideload env var across all of
  them, see `.env.example`.
- RCT2/RCT3 downloads use `lgogdownloader --download --game <slug>
  --include basegame_installers`, not explicit `--download-file`
  fileids - avoids needing to know/guess exact fileids, and
  `basegame_installers` already excludes DLC/extras/patches/langpacks.
  DAO still uses explicit fileids (`en1installer0..6`) because
  `--download --game` would also pull GOG's separate ~19GB "(Classic)"
  build of the same product.
- Inno Setup installers (DAO, RCT3) run with `/SP- /SUPPRESSMSGBOXES
  /VERYSILENT` - the first two alone still flash the installer GUI;
  `/VERYSILENT` is what actually suppresses it while keeping the real
  installer logic (registry writes etc.) intact. Don't switch these to
  `innoextract` (like RCT2 does) - that only unpacks files, skipping
  any `[Registry]`/`[Run]` script logic the installer might depend on;
  safe for RCT2 only because OpenRCT2 never touches Windows registry
  state.
