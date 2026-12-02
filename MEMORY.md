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
- **DAO cutscenes/movies render below or off the visible screen under
  wined3d**: turned out to be a `wined3d` rendering bug, not the
  native-Windows aspect-ratio bug this was first assumed to be. Ruled
  out `DisableAspectRatioCorrection=1` AND windowed mode via real tests
  (`scripts/set-dao-settings.py` can still set either, just not a fix
  for this). Confirmed fixed by switching to DXVK (`useVulkan = true`,
  the package's default) - tested working on both COSMIC and XFCE. Not
  yet tested on Enlightenment, where DXVK is known to crash outright
  (see below) - so this bug and that crash currently fight each other
  with no single renderer choice solving both there. See "Renderer
  choice tradeoffs" below for the full picture across desktops.
- **DAO crashes on in-game resolution change under wined3d**: log showed
  `wined3d_swapchain_resize_buffers Something's still holding back
  buffer 0` right at the crash - a known class of `wined3d` OpenGL
  backend bug (buffer-resize-on-device-reset), not fixable from
  `package.nix`. Hit after someone set `useVulkan = false` for
  `dao` in `flake.nix`, forcing `wined3d`/OpenGL instead
  of the package's default DXVK. Also saw `libEGL: failed to create
  dri2 screen` on an NVIDIA GPU (`10de:134e`), suggesting the GL/EGL
  path was already degraded on that system independent of this bug.
  Fixed by reverting to the default `useVulkan = true` (DXVK) - its
  Vulkan-based device-reset handling doesn't share this bug and skips
  the Mesa GL/EGL path entirely. If `useVulkan = false` is ever set
  again, expect this to resurface.
- **Wine Mono install prompt broke unattended installs**: the first
  time a fresh Wine bottle was created for `dao`/`rct3`/`anachronox`,
  Wine popped up a GUI dialog asking to download/install Mono, right
  in the middle of what's supposed to be a silent, unattended
  `winAppInstall` run. Nothing to do with `winetricks -q` (which was
  already correctly unattended) - this is Wine's own first-run nag,
  independent of any game installer or winetricks verb. Fixed by
  setting `enableMonoBootPrompt = false;` in all three Wine-based
  games' `package.nix` - a built-in erosanix `mkWindowsAppNoCC` option
  (default `true`) that sets DLL overrides (`mscoree=d;mshtml=d`) when
  the bottle is first created specifically to bypass this prompt. None
  of these games need .NET (Mono) or an embedded HTML renderer
  (Gecko), so disabling both is safe.

## Environment quirks (not fixable from package.nix)

- **Wine mouse cursor offset - resolved, was a system-level NixOS
  generation issue, not this repo**: clicks land off-target (need to
  click slightly above-and-left of the visible cursor) in Wine app
  windows. Three theories tried before finding the real cause, each
  contradicted by a later test - generic XWayland display-scale bug
  under COSMIC/Smithay, DXVK-specific, and which GPU renders (Intel vs.
  NVIDIA via this repo's `.env` PRIME vars) - see git history of this
  file if the detail is ever needed again. The actual cause: which
  NixOS generation was booted. The generation with NVIDIA offload
  disabled at the **system** level (NixOS config, not this repo's
  `.env`) works correctly with no offset. Forcing
  `__NV_PRIME_RENDER_OFFLOAD=1` in this repo's `.env` while booted into
  a generation with inconsistent/different system-level offload config
  is what produced the earlier contradictory results across tests -
  the repo-level env var and the system's own config were fighting each
  other depending on which generation happened to be active. Not
  fixable from `package.nix` - this is a host NixOS config concern. If
  it recurs, check the booted generation's NVIDIA offload config first,
  before anything in this repo.
- **DAO crashes on launch under Enlightenment (DXVK/X11 DRI3)**:
  `log.txt` showed DXVK successfully creating its Vulkan swapchain/
  presenter (1024x768, healthy up to that point), then an immediate
  X error - `BadMatch (invalid parameter attributes)`, major opcode
  149, minor opcode 4 - and the app exits. Opcode 149 is DRI3 (verified
  via `xdpyinfo -queryExtensions`); minor opcode 4 is `FenceFromFD`,
  DRI3's GPU-sync fence request that Vulkan's X11 presentation path
  depends on. Different bug from the `wined3d` buffer-resize one above -
  this one happens specifically under Enlightenment with DXVK active,
  while that one happened under the previous (Wayland/Smithay) desktop
  with `wined3d` active, so switching `useVulkan` doesn't dodge this one.
  Switching to `wined3d` (`useVulkan = false`) avoids the crash but
  makes framerate noticeably worse - the log showed Wine's own
  `wow64_map_buffer Doing a copy of a mapped buffer (expect performance
  issues)` diagnostic, a real overhead inherent to wined3d's 32-bit-on-
  64-bit OpenGL path that DXVK doesn't have.

  Initially suspected this was specific to the NVIDIA proprietary driver
  (the GPU that kept showing up in the earlier `libEGL`/dri2 noise on
  this same system) - this system has an NVIDIA dGPU and an Intel iGPU
  as separate Vulkan devices, so tried forcing DXVK onto Intel via
  `DXVK_FILTER_DEVICE_NAME=Intel` (a real DXVK env var, set in `.env` -
  not something to hardcode into `package.nix`, since it'd force every
  user of this flake onto "Intel" regardless of their own GPU setup).
  **Disproven**: confirmed via log (`Creating device: Intel(R) HD
  Graphics 620 ...`) that DXVK really was running on Intel's standard
  Mesa driver, and it crashed with the identical `BadMatch`/DRI3
  `FenceFromFD` error anyway. (Separately, interesting but unrelated:
  this system's NVIDIA driver, 535.32.1, doesn't support a Vulkan
  feature DXVK 3.1.1 requires - `khrLoadStoreOpNone` - so DXVK would
  have skipped it and picked Intel automatically even without the
  filter.) So this isn't GPU-vendor/driver-specific at all - it's
  Enlightenment's own compositor/DRI3 handling, full stop, and there's
  no GPU-selection trick left to try. Not fixable from
  Wine/DXVK/`package.nix` config. Remaining things to try are all on
  the Enlightenment side: disable compositing/effects for fullscreen
  windows, or try windowed mode instead of fullscreen.

### DAO renderer choice tradeoffs, by desktop

`useVulkan` (DXVK, the package default) vs `useVulkan = false`
(`wined3d`) behaves differently per desktop environment - no single
choice is known to be bug-free everywhere yet:

| Desktop | DXVK | wined3d |
| --- | --- | --- |
| COSMIC (Wayland) | videos fine; cursor fine (was a NixOS-generation issue, not DXVK) | videos broken; resolution-change crash risk |
| XFCE | videos fine | not specifically tested |
| Enlightenment (X11) | crashes outright (DRI3 `FenceFromFD`) | videos broken; resolution-change crash; worse performance |

COSMIC and XFCE: use DXVK (the default) - fixes videos, no known
DXVK-specific issue once the host's NVIDIA offload config is sane (see
the cursor-offset entry above). Enlightenment: currently no good option
- DXVK crashes on launch, `wined3d` avoids that but hits the
video-positioning bug and the resolution-change crash. If Enlightenment
support matters, that's the next thing to actually resolve rather than
work around.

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
  `rct3` to completion and reporting back what's there.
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
- `scripts/set-dao-settings.py` (originally a bash script) takes
  generic `Key=Value` args matching `DragonAge.ini`'s own key names,
  rather than a hand-mapped flag per setting (`fullscreen`, `fix-video`,
  etc.) - the flag approach doesn't scale to covering every setting in
  the file. Rewritten from bash to Python specifically for this: sed's
  `/` delimiter breaks on values containing a slash or other
  regex-special character, which a generic by-value-content interface
  would eventually hit. Uses a `#!/usr/bin/env nix-shell` /
  `#!nix-shell -i python3 -p python3` shebang rather than assuming
  system Python exists (this is a NixOS machine with no Python
  installed globally) - also added `pkgs.python3` to the root
  `devShell` so it's directly on `$PATH` inside `nix develop` too,
  without needing the shebang's own nix-shell layer.
- Flake attribute names (`packages.${system}.*`/`apps.${system}.*` in
  `flake.nix`) are the same short nicknames used everywhere else (`dao`,
  `rct2`, `rct3`, `anachronox`), not the packages' own descriptive
  `pname`s (`dragon-age-origins`, `rollercoaster-tycoon-2`, ...), which
  are left alone - changing `pname` would rename the actual Nix store
  derivation/binary and risk touching `fileMap` paths tied to existing
  save data. This was originally mismatched (flake attrs used the full
  `pname`-style names), which meant the justfile's `debug` recipe needed
  its own nickname->attribute `case` statement just to cope. Renamed the
  flake attrs to match the nicknames instead of carrying that mapping
  forward - `debug` (and every other recipe) now just forwards
  `{{game}}` straight through to `nix run .#{{game}}` with no mapping
  anywhere. When adding a new game, use its nickname as both the flake
  attribute and the justfile recipe name from the start.
