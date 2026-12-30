# memory.md

Working notes for this repo - decisions, known bugs, and open
questions that don't belong in `AGENTS.md` (stable architecture) or a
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
- The Elder Scrolls III: Morrowind - GOTY Edition: product id
  `1435828767`, gamename `the_elder_scrolls_iii_morrowind_goty_edition_game`
  (API-reported slug, used as-is in `package.nix`) - confirmed working
  via a real `lgogdownloader --download` run.
- Rayman Origins: product id `1207659234`, gamename `rayman_origins`
  - confirmed via `lgogdownloader --list=details`: two-part installer
  (`setup_rayman_origins_1.0.32504_(18757).exe` + `-1.bin`),
  `basegame_installers` pulls both.
- Army Men (1998): product id `1337763972`, gamename `army_men` -
  confirmed via `lgogdownloader --list=details`: single installer
  (`setup_army_men_2.0.0.6.exe`, version `1.2 (gog-6)`), no DLC.
- Beneath a Steel Sky (1994): product id `1207658695`, gamename
  `beneath_a_steel_sky` - confirmed via `lgogdownloader --list=details`:
  ships both a Windows Inno Setup installer
  (`setup_beneath_a_steel_sky_1.0_(20270).exe`, 87 MiB) and a Linux
  MojoSetup installer (`beneath_a_steel_sky_en_gog_2_20150.sh`, 100 MiB).
  `package.nix` passes `--platform windows` to avoid downloading both.
- BioShock (original, 2007 - NOT Remastered): product id `2022341186`,
  gamename `bioshock` - confirmed via `lgogdownloader --list=details`.
  English v1.1 installer is
  `setup_bioshock_1.1_(25450).exe` + `-1.bin`. The anchored
  `--game "^bioshock$"` filter is deliberate so a similarly named
  Remastered product cannot be selected.
- BioShock 2 (original, 2010 - NOT Remastered): product id
  `1806891286`, gamename `bioshock_2` - confirmed via
  `lgogdownloader --list=details` + `innoextract --gog-game-id`:
  four-part installer (`setup_bioshock_2_1.5.0.019_(25143).exe` +
  3 `.bin` parts), Inno Setup 5.6.2. An unanchored
  `--game bioshock_2` also matches the separate
  `bioshock_2_remastered_game` product (id `1482265668`) -
  `package.nix` anchors `^bioshock_2$`.
- Call of Cthulhu: Dark Corners of the Earth (2006): product id
  `1189711155`, gamename
  `call_of_cthulhu_dark_corners_of_the_earth_game` - single installer
  file (`setup_call_of_cthulhu_dark_corners_of_the_earth_1.0(a)_(33564).exe`,
  build 1.0(A)), Inno Setup 5.6.2, no DLC. Real exe
  `Engine/CoCMainWin32.exe` (per GOG's `goggame-*.info` playTask);
  `Engine/CoCDCoTELauncher.exe` is only the .NET Settings tool.
- Carmageddon TDR 2000 (2000): product id `1146738698`, gamename
  `carmageddon_tdr_2000` - confirmed via `lgogdownloader --list=details`
  and `innoextract --gog-game-id`: single installer file
  (`setup_carmageddon_tdr2k_1.0_(17943).exe`, version `1.0`), no
  separate DLC (The Nosebleed Pack is included in the base files). Real
  exe `TDR2000.exe` at install root `GOG Games/Carmageddon TDR2K`.
- Day of the Tentacle Remastered (2016): product id `1456922969`,
  gamename `day_of_the_tentacle_remastered` - confirmed via
  `lgogdownloader --list=details` and live download: ships Windows
  (`1.3.11 (B)`), macOS (`1.4 (B)`), and Linux (`1.4.1 (gog-2)`)
  installers. `package.nix` uses the native Linux MojoSetup installer
  (`--platform linux`, `gog_day_of_the_tentacle_remastered_2.1.0.2.sh`,
  2.15 GiB, single file, no DLC).
- Deus Ex: Game of the Year Edition (2000): product id `1207658995`,
  gamename `deus_ex` (single installer
  `setup_deus_ex_goty_1.112fm(revision_1.6.3.0)_(51757).exe`, ~525 MiB);
  official free DLC Deus Ex Revision Mod: product id `1525634891`, DLC
  gamename `deus_ex_revision_mod` (two-part installer
  `setup_deus_ex_revision_1.112fm(revision_1.6.3.0)_(51757).exe` +
  `-1.bin`, ~3.29 GiB). Confirmed via `lgogdownloader --list=details`,
  `innoextract --gog-game-id`, and live installs.
- Dex (2015): product id `1929434313`, gamename `dex` - confirmed via
  `lgogdownloader --list=details` and live download: ships Windows,
  macOS, and Linux (`6.0.0.0 Build 5553`,
  `dex_en_6_0_0_0_build_5553_17130.sh`, ~2.02 GiB) installers, plus
  obsolete older Linux patches (`5.2.1.1`..`5.4.0.0`) that
  `--include basegame_installers` excludes.
- DISTRAINT: Deluxe Edition (2015): product id `1180040534`,
  gamename `distraint_deluxe_edition` - confirmed via
  `lgogdownloader --list=details`. English v1.1 single-file installer:
  `setup_distraint_deluxe_edition_1.1_(45329).exe` (145,752,064 bytes).
- Dragonsphere (1994): product id `1207658927`, gamename `dragonsphere` -
  confirmed via `lgogdownloader --list=details`. English Linux installer
  `gog_dragonsphere_2.0.0.3.sh` (82,837,504 bytes); Windows and macOS
  installers also exist, so the wrapper must pass `--platform linux`.
- Dungeons 2 (2015): product id `1436885138`, gamename `dungeons_2` -
  confirmed via `lgogdownloader --list=details`. English Linux installer
  `gog_dungeons_2_2.0.0.1.sh` (2,621,440,000 bytes; GOG version
  `1.6.1 (gog-1)`). Windows and macOS installers and three separate DLC
  products also exist; the package uses `--platform linux` and packages
  only the base game.
- Eschalon: Book I (native Linux): GOG product id `1207659221`, gamename
  `eschalon_book_i` - confirmed via `lgogdownloader --list=details`.
  English installer `gog_eschalon_book_i_2.0.0.5.sh` (110,100,480 bytes;
  game version 1.06). The 32-bit payload extracts from `data/noarch` and
  uses GOG's `start.sh`/bundled `aoss` audio wrapper.
- Fallout (1997): legacy standalone GOG product id `1440148836`, slug
  `fallout_game` (distinct from the newer `fallout` product id `1440166342`).
  `lgogdownloader --list=details` confirms the English 1.2 Windows installer
  `setup_fallout_1.2_(27130).exe` (1,048,576 bytes) plus
  `setup_fallout_1.2_(27130)-1.bin` (718,274,560 bytes). `innoextract --gog`
  exposes uppercase `MASTER.DAT`, `CRITTER.DAT`, and `DATA/SOUND/MUSIC`;
  listing without `--gog` only shows the Inno `app/` entries.
- Fallout 2 (1998): GOG product id `1440151285`, slug `fallout_2_game` -
  confirmed via `lgogdownloader --list=details` and
  `innoextract --gog-game-id`. English `1.02 GOG v1` Windows installer is
  `setup_fallout_2_1.02_gog_v1_(77792).exe` (1,048,576 bytes) plus
  `setup_fallout_2_1.02_gog_v1_(77792)-1.bin` (752,877,568 bytes), Inno Setup
  5.6.2 (unicode). Extracts lowercase `master.dat`, `critter.dat`,
  `patch000.dat`, `f2_res.dat`, `sfall.dat`, `data/`, and
  `sound/music/*.acm` at the extraction root, with stock configs under
  `__support/app/{fallout2.cfg,f2_res.ini,ddraw.ini}` and Windows
  DirectX/.NET redistributables under `__redist/`.
- Fallout 3: Game of the Year Edition: GOG product id `1454315831`, slug
  `fallout_3_game_of_the_year_edition_game` (confirmed via GOG's product API).
  GOGDB currently marks it as not in the store, while the API still reports
  it installable for entitled accounts. English 1.7.0.3 installer is
  `setup_fallout_3_1.7.0.3_(12034).exe` (1,048,576 bytes) plus
  `-1.bin` (4,293,918,720 bytes) and `-2.bin` (3,282,042,880 bytes).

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
- **RCT3 hangs at "Collecting Resources"**: two distinct causes.
  1. The original 2004 engine has a resource-loading thread-pool race
     that locks up on systems with more than ~2 logical cores - a bug in
     the game itself, not Wine, that affects native Windows on modern
     multi-core machines too. Worked around with `taskset -c 0,1` in
     `winAppRun`, the Linux equivalent of Windows' "Set Affinity"
     workaround. If it still hangs, try narrowing to a single core
     (`taskset -c 0`).
  2. Under Wine 11.0, `winetricks quartz` (native `quartz.dll`) hangs
     during DirectShow audio init on `music/Summer Air.wma`, and even
     with Wine's built-in `quartz.dll`, `devenum` calling
     `midiOutGetNumDevs()` triggers the same Wine 11.0 `mmdevapi` /
     `winealsa.drv` MIDI notification-thread deadlock seen in
     `DAOriginsLauncher.exe` above: `mmdevapi` loads `winealsa.drv` as
     the MIDI driver, reports 0 MIDI devices, and `winmm` immediately
     calls `CloseDriver` -> `DriverProc(DRV_FREE)` ->
     `WaitForSingleObject(notify_thread_handle, INFINITE)`. Fixed by
     removing `winetricks -q quartz` and setting
     `WINEDLLOVERRIDES="...;winealsa.drv=d"` in `winAppRun` (game audio
     still runs through `winepulse.drv`). Confirmed reaching the main
     menu on a real run.
- **DAO cutscenes/movies render below or off the visible screen under
  wined3d**: turned out to be a `wined3d` rendering bug, not the
  native-Windows aspect-ratio bug this was first assumed to be. Ruled
  out `DisableAspectRatioCorrection=1` AND windowed mode via real tests
  (`set-dao-settings.py` can still set either, just not a fix
  for this). Confirmed fixed by switching to DXVK (`enableVulkan = true`,
  the package's default) - tested working on both COSMIC and XFCE. Not
  yet tested on Enlightenment, where DXVK is known to crash outright
  (see below) - so this bug and that crash currently fight each other
  with no single renderer choice solving both there. See "Renderer
  choice tradeoffs" below for the full picture across desktops.
- **DAO crashes on in-game resolution change under wined3d**: log showed
  `wined3d_swapchain_resize_buffers Something's still holding back
  buffer 0` right at the crash - a known class of `wined3d` OpenGL
  backend bug (buffer-resize-on-device-reset), not fixable from
  `package.nix`. Hit after someone set `enableVulkan = false` for
  `dao` in `flake.nix`, forcing `wined3d`/OpenGL instead
  of the package's default DXVK. Also saw `libEGL: failed to create
  dri2 screen` on an NVIDIA GPU (`10de:134e`), suggesting the GL/EGL
  path was already degraded on that system independent of this bug.
  Fixed by reverting to the default `enableVulkan = true` (DXVK) - its
  Vulkan-based device-reset handling doesn't share this bug and skips
  the Mesa GL/EGL path entirely. If `enableVulkan = false` is ever set
  again, expect this to resurface.
- **Rayman Origins installer aborts in silent mode**: running the
  GOG installer under Wine with `/SILENT` or `/VERYSILENT` (the
  switches dao/rct3 use) exits within seconds having installed
  nothing - Inno's `/LOG` shows `Current Page: Welcome` then
  `Failed to proceed to next wizard page; aborting` (EAbort).
  Ruled out during debugging: cwd/entry path (absolute vs relative,
  parentheses in the filename), free disk space (121G avail), and
  `/NOGUI` (same abort). The wizard only proceeds when clicked
  through interactively (Welcome -> Options -> Installing in
  `/LOG`). `package.nix` therefore unpacks the installer with
  `innoextract --gog` instead (app/ -> install root) and reproduces
  the relevant [Run]/.script effects manually: runs the extracted
  MSVC2008 vcredist_x86 and DirectX Jun2010 redistributables
  (non-fatally), writes the language registry value, and
  `winetricks -q xact`. Confirmed via `just debug rayman-origins`:
  first run extracts + launches fullscreen 1920x1080 under DXVK,
  settings (`settings-*.reg`) and `Savegame_0` persist to
  ~/.local/share/rayman-origins/, second run reuses the cached
  layer. Gameplay past the menus not yet exercised. (An earlier
  failed attempt also showed a FUSE "Transport endpoint is not
  connected" on the wineprefix after a long lgogdownloader
  download - that run's installer never started; the silent-mode
  abort above reproduces reliably in a plain prefix, unrelated.)
- **Army Men menu mouse cursor offset under cnc-ddraw**: confirmed by
  disassembling `Armymen.exe` (`0x41f4e0`-`0x41f6c0`, `0x420283`) +
  reading `cnc-ddraw` v7.1.0.0 (`wndproc.c`, `directinput.c`, `dd.c`)
  and Wine 11.0 (`dinput_main.c`). `Armymen.exe` acquires DirectInput
  `SysMouse` with `DISCL_EXCLUSIVE | DISCL_FOREGROUND` (`0x5`),
  maintains its own 640x480 cursor (`cursor.bmp`), and calls
  `PostMessageA(hwnd, WM_MOUSEMOVE/WM_LBUTTON*, 0, MAKELPARAM(x, y))`
  with already-640x480 coords. With `fullscreen=true`, `maintas=true`,
  `adjmouse=true`, `no_dinput_hook=false`: (1) `cnc-ddraw`'s
  `fake_WndProc` subtracts the pillarbox `x_adjust` and multiplies by
  `unscale_x/y` on those already-640x480 messages; (2) `cnc-ddraw`'s
  DirectInput hook downgrades `DISCL_EXCLUSIVE` to
  `DISCL_NONEXCLUSIVE`, so Wine keeps delivering legacy OS
  `WM_MOUSEMOVE`/click events at the hidden OS cursor (desynced from
  the 2x-delta DirectInput `cursor.bmp`). Fixed by setting
  `lock_mouse_top_left=true` (`x_adjust=y_adjust=0`, `adjmouse=false`
  -> 1:1 pass-through) and `no_dinput_hook=true` (preserves
  `DISCL_EXCLUSIVE` -> Wine sets `RIDEV_NOLEGACY` and suppresses
  conflicting OS mouse messages) in `[Armymen]` of `ddraw.ini`.
  Confirmed working on a live session through three completed missions.
- **Call of Cthulhu crashes on launch playing WMV intros (Wine 11.0
  `wmvcore.dll` delay-loads unimplemented
  `winegstreamer_create_wm_sync_reader`)**: log showed DXVK creating
  its device fine, then `DelayLoadFailureHook failed to delay load
  winegstreamer.dll.winegstreamer_create_wm_sync_reader` + `wine:
  Call ... to unimplemented function ..., aborting` (Wine crash
  dialog). Binary-searching Wine's i386 DLLs showed the only
  importer of that symbol is `wmvcore.dll` (reached via `qasf.dll` /
  the MF source reader) - neither `mfplat` nor `winegstreamer`
  overrides help, since the function is absent from 11.0's
  `winegstreamer.dll` exports entirely (disabling `mfplat=d` was
  tried first and changed nothing). Native-codec routes also fail:
  the bundled `Installers/Codecs/WM9Codecs.exe` exits without
  installing (it requires Windows Media Player 7+, which Wine's
  `wmp.dll` stub doesn't satisfy - confirmed live: it pops that
  exact dialog), and winetricks has no working WMP-codecs verb
  (`allcodecs` explicitly excludes WMP; no `wmcodecs` verb exists).
  Fixed by `WINEDLLOVERRIDES="...;wmvcore=d"` in `winAppRun`: the ASF
  reader then fails gracefully (`Library wmvcore.dll ... not found`
  via `qasf.dll`) and the game skips the WMV intros/cutscenes,
  reaching the main menu (in-engine menu background confirmed on
  screen). Videos are the cost - revisit if Wine devel/Proton
  implements the sync reader. Related first-run wart fixed in the
  same pass: the installer's captured settings default to 800x600,
  rendering in a corner of the desktop-sized Wine window;
  `winAppPreRun` now bumps `ScreenWidth`/`ScreenHeight` to the
  `xrandr`-detected mode while the registry still holds the 800
  default (a launcher-chosen resolution is left alone). Verified:
  silent reinstall from local installer files, log line `Setting
  game resolution to 1920x1080`, zero aborts, fullscreen `CoCDCOTE`
  window at the menu.
- **Deus Ex: Revision hangs on launch under Wine 11.0 (`RGalaxy.dll`
  deadlock)**: both `OpenGLDrv` and `D3D9Drv` (DXVK) hung immediately
  on startup with repeating
  `err:sync:RtlpWaitForCriticalSection section 1067B670 "?" wait timed
  out in thread ..., blocked by 00ec, retrying (60 sec)` right after
  Aureal A3D CLSID lookup errors. Checking PE `ImageBase`/`SizeOfImage`
  across `Revision/System/*.dll` showed `0x1067B670` is directly inside
  `RGalaxy.dll` (`0x10600000 + 0x000a1000`, `AudioDevice=RGalaxy.GalaxyAudioSubsystem`).
  Fixed by pre-seeding `Revision.ini` in `winAppInstall` with
  `AudioDevice=ALAudio.ALAudioSubsystem` (Revision's bundled OpenAL
  driver, `ALAudio.dll` + `OpenAL32.dll`) and `FirstRun=1100` (so the
  first-run wizard doesn't override `D3D9Drv` or `ALAudio`). Confirmed
  via an ~9-minute live gameplay session at `1920x1080` under DXVK
  with zero deadlocks, audio working, saves persisting, and clean exit.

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
  with `wined3d` active, so switching `enableVulkan` doesn't dodge this one.
  Switching to `wined3d` (`enableVulkan = false`) avoids the crash but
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
- **Anachronox fullscreen requires `gamescope` on modern Wayland
  displays**: confirmed via real runs (`anachronox.log` with
  `+waylanddrv`) plus reading Wine 11.0's source
  (`dlls/win32u/window.c`'s `is_fullscreen()`). The engine's built-in
  resolution presets (`u_gl_mode`, confirmed via `anox_640gl.bat`/
  `anox_800gl.bat`/`anox_1280gl.bat` and live window rects) top out at
  mode `8` = `1280x960` (4:3, not `1280x1024`). Under direct
  `waylanddrv`, `eDP-1` only advertises its native `1920x1080` mode, so
  enabling fullscreen (`u_vid_fullscreen "1"`) causes
  `NtUserChangeDisplaySettings` to return `-2` (`DISP_CHANGE_BADMODE`)
  for both `1280x960` and the `640x480` fallback, making `anox.exe`
  abort fullscreen and fall back to windowed `640x480` (which COSMIC
  then tiles rather than fullscreens). Direct `x11drv`/XWayland lets
  the game fake a shrunk virtual monitor via XRandR, but the host
  compositor never scales it up, leaving a small/mispositioned window.
  Worked around in `anachronox/package.nix` by wrapping `winAppRun` in
  `gamescope` by default (`useGamescope = true`, `gamescopeArgs = [
  "-f" "-S" "fit" ]`, with `-W`/`-H` autodetected at launch via
  `wayland-info -i wl_output` / `xrandr --current` and `-w`/`-h`
  autodetected from `GLOBAL/settings.cfg`'s `u_gl_mode` [default
  `640x480`] unless explicitly overridden in `gamescopeArgs`, and
  `graphicsDriver` defaulting to `"auto"` so Wine uses `x11drv` inside
  gamescope's internal XWayland while gamescope itself runs natively on
  Wayland; `useGamescope = false` falls back to `graphicsDriver =
  "prefer-wayland"`). Confirmed autodetection working on a real run
  (`output 1920x1080, game 1280x960 (u_gl_mode=8)`). Hit an exit hang on
  that run: when `anox.exe` exited, `gamescopereaper` killed `wineserver`
  via process-group signal while missing `winedevice.exe` (which runs in
  its own PGID - upstream ValveSoftware/gamescope #1482), then hung in
  `do_wait` waiting on `winedevice.exe` (`anon_pipe_read`) forever. Fixed
  by wrapping `$WINE anox.exe` inside gamescope in a `"$BASH" -c` wrapper
  that runs `timeout 5 wineserver -w || wineserver -k9` before exiting so
  all Wine daemons are reaped before `gamescopereaper` tears down -
  confirmed exiting cleanly (`Primary child shut down!`, `winAppPostRun`,
  `App exited.`, zero leftover processes) on a real run. Avoided
  `--force-grab-cursor` by default since it often breaks Wine menu cursor
  bounds.
- **Anachronox too dark under Wayland/gamescope**: `ref_gl.dll`
  implements `u_gl_gamma` via Win32 `SetDeviceGammaRamp`, which maps to
  X11 CRTC gamma ramps and is a no-op under XWayland/gamescope (so the
  in-game gamma slider / `u_gl_gamma` in `GLOBAL/settings.cfg` has no
  effect). Worked around in `anachronox/package.nix` by reading
  `u_gl_gamma` from `GLOBAL/settings.cfg` and, when != `1.0` (and no
  `--reshade-effect` is already passed), generating a small
  `anachronox-gamma.fx` ReShade shader (`pow(color, 1.0 / u_gl_gamma)`)
  under `~/.local/share/gamescope/reshade/Shaders/` and passing
  `--reshade-effect anachronox-gamma.fx --reshade-technique-idx 0` to
  gamescope - confirmed working on a real run (`gamma 1.448`,
  `AnachronoxGamma` / `PS_Gamma`).

### DAO renderer choice tradeoffs, by desktop

`enableVulkan` (DXVK, the package default) vs `enableVulkan = false`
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

- **RCT3 executable name - resolved**: confirmed via real runs to be
  `RCT3.exe` under `GOG Games/RollerCoaster Tycoon 3 Complete Edition/`
  (not `RCT3plus.exe`). `package.nix` still checks `RCT3plus.exe` first
  with `RCT3.exe` as fallback, which finds it cleanly.
- **RCT3 save/settings location - resolved**: confirmed via a real run.
  Settings live at
  `drive_c/users/$USER/AppData/Roaming/Frontier/RCT3/Options.txt`
  (Frontier, not Atari), and saved parks live at
  `drive_c/users/$USER/Documents/RCT3`. `winAppInstall` detaches Wine's
  default `Documents` -> `~/Documents` symlink (replacing it with a real
  directory in the app layer) so `fileMap` can persist both cleanly to
  `~/.local/share/rollercoaster-tycoon-3/{saves,config}` without
  `erosanix`'s `map_file` leaving `RCT3.<uuid>` backup symlinks inside
  `~/Documents/`.
- **Anachronox install flags - resolved**: originally written entirely
  from Lutris's community install script (`/silent /nogui`), on the
  assumption this GOG release predates Inno Setup. A real run showed
  otherwise - the install dir has `unins000.ini` (an Inno Setup
  uninstaller artifact) alongside GOG's newer Galaxy Client Technology
  helper (`GCT Setup.exe`), so switched to the same `/SUPPRESSMSGBOXES
  /VERYSILENT` switches used for DAO/RCT3; confirmed working on a real
  run (installs silently, `anox.exe` launches). `cliInstall` (default
  `true`, `package.nix`) wraps this flag choice so it can be turned off
  to watch the installer's own wizard instead.
- **Anachronox save/settings location - resolved**: confirmed via a
  real run. Both saves and settings live under `anoxdata/SAVE` inside
  the install dir, split into `GLOBAL/settings.cfg` (video/audio cvars,
  e.g. `u_vid_fullscreen`) and `<username>/settings.cfg` (input/camera
  cvars, `<username>` = plain `$USER`), plus `GLOBAL/anoxsave999.sav`.
  Format is Quake-II-style `set name "value"` lines, not DAO's ini
  `Key=Value`. Persisted via `fileMap` to
  `~/.local/share/anachronox/save`; editable directly with
  `set-anachronox-settings.py` (`just set-anachronox-settings`).
- **Morrowind - mostly resolved on a real run**: `gogGame` slug
  (see "GOG product IDs" above) and the `innoextract`-reproduced
  layout (a `Data Files` subdirectory under `~/.cache/morrowind-data`,
  containing `Morrowind.esm`/`Tribunal.esm`/`Bloodmoon.esm` and their
  matching `.bsa` archives) both confirmed working as written.
  **`--fallback-archive` must be passed explicitly** - OpenMW does
  NOT auto-scan `--data-local` for `.bsa` archives; its default value
  is literally the string `"fallback-archive"` (not a real file), so
  without the flag every texture/icon living inside a BSA (not as a
  loose file) silently fails with "Resource ... not found" even
  though the archive is right there and genuinely contains it
  (verified directly with `bsatool list` against `Morrowind.bsa`).
  `package.nix` now passes `--fallback-archive=Morrowind.bsa` (and
  the two expansions) explicitly - fixed after a real run showed a
  wall of missing-texture errors despite a clean load/menu/quit.
  Still untested: actual gameplay beyond the main menu. See "Known
  gaps" in `morrowind/README.md`.
- **Army Men (1998) - resolved**:
  `gogGame = "army_men"` (product id `1337763972`), silent Inno Setup
  install (`/SP- /SUPPRESSMSGBOXES /VERYSILENT`) exits 0 and installs
  to `GOG Games/Army Men/Armymen.exe`. GOG ships no DirectDraw wrapper
  - only Windows `.sdb` shims (`ForceDirectDrawEmulation`,
  `SingleProcAffinity`, etc.) that Wine ignores - so `package.nix`
  bundles `FunkyFr3sh/cnc-ddraw` (`v7.1.0.0`, `useCncDdraw = true`,
  `WINEDLLOVERRIDES="ddraw=n,b"`) and pins to core 0 (`taskset -c 0`).
  Verified through three completed missions: saves (`*.asf` in
  `SaveGames/` via `fileMap`), custom key/joystick configs
  (`custom.cfg`, `joystick.cfg`), `ddraw.ini`, and registry
  (`settings-system.reg` from `Software\The 3DO Company\Army Men`) all
  persist cleanly to `~/.local/share/army-men/`.
- **Beneath a Steel Sky (1994) - resolved**: `gogGame =
  "beneath_a_steel_sky"` (product id `1207658695`), `innoextract`
  unpacks `sky.dnr`, `sky.dsk`, and `sky.cpt` (byte-identical to
  nixpkgs's `scummvm` 2026.4.0 `share/scummvm/sky.cpt`) directly at the
  extracted root, and `scummvm` runs `sky:sky` (`v0.0372 CD/DOS`)
  natively (`--fullscreen --aspect-ratio --path=... sky:sky`), no Wine.
  Verified through live gameplay on Wayland with saves persisting to
  `~/.local/share/scummvm/saves/SKY-VM.*`.
- **BioShock (original, 2007) - live-tested (2026-12-22)**:
  `gogGame = "bioshock"` (product id `2022341186`);
  `lgogdownloader --list=details` confirmed the exact slug and English
  v1.1 two-part installer. The package expects the GOG default install
  path `GOG Games/BioShock` and starts
  `Builds/Release/Bioshock.exe`; PCGamingWiki lists the save and config
  directories as `Documents/Bioshock` and `%APPDATA%/Bioshock`. The game
  booted with graphics and sound working; a dated `.bsb` save and
  `AutoSave.bsb` appeared under
  `~/.local/share/bioshock/saves/SaveGames`, config files appeared under
  `~/.local/share/bioshock/config`, and resuming from the save worked.
  Persistence across separate launcher runs has not yet been verified.
- **BioShock 2 (original, 2010) - resolved**: `gogGame =
  "bioshock_2"` (product id `1806891286`), silent Inno Setup install
  (`/SP- /SUPPRESSMSGBOXES /VERYSILENT`) exits cleanly and installs
  to `GOG Games/BioShock 2`, real exe
  `SP/Builds/Binaries/Bioshock2.exe` (the 6.5 KiB
  `Bioshock2Launcher.exe` stub next to it is skipped). This GOG
  build is the Steamworks-based binary - `Galaxy.dll`/`Steam.dll`
  ship in `SP/Builds/Binaries`, there is no `xlive.dll`/GFWL and no
  MP folder (single-player only; Minerva's Den + Protector Trials
  are in the base files) - so settings land in
  `AppData\Roaming\Bioshock2Steam\*.ini`, NOT the
  `AppData\Roaming\Bioshock2\` folder PCGamingWiki lists for the
  Windows/GOG build. Initially mapped both candidate folders;
  a real run wrote only `Bioshock2Steam\`, so the map was pruned
  to that alone. Saves (`Documents\Bioshock2\SaveGames\*.bsb`) and
  settings (`Bioshock2SP.ini`/`User.ini`/`Shared.ini`) both persist
  via `fileMap` to `~/.local/share/bioshock-2/{saves,config}`.
  DXVK on by default (game defaults to DirectX 10 under it).
  Verified over two runs: silent install + ~8 min gameplay first
  run, then a fresh-layer second run where two `.bsb` saves and
  rewritten `.ini` settings persisted on exit. Known unaddressed:
  PCGamingWiki's 32-bit 2 GB LAA late-session crash/fragmentation
  issue - not hit in testing, no LAA patch applied.
- **Carmageddon TDR 2000 (2000) - verified to main menu (2026-12-21)**:
  `gogGame = "carmageddon_tdr_2000"` (product id `1146738698`),
  installs to `GOG Games/Carmageddon TDR2K/TDR2000.exe`. Two quirks
  confirmed in scratch tests and wired into `package.nix`:
  1. **Silent installer abort**: `/VERYSILENT` aborts immediately with
     `Failed to proceed to next wizard page; aborting` (EAbort, same as
     Rayman Origins). Running with `/LANG=English /SP-
     /SUPPRESSMSGBOXES` (without `/VERYSILENT`, matching Lutris's GOG
     script) lets the wizard window auto-advance unattended to
     completion.
  2. **D3D7 mode-setting fails on single-mode Wayland/XWayland
     displays**: plain launch, `-f`, nested `gamescope` (at both
     1024x768 and 640x480), forced Intel Mesa (`DRI_PRIME=0`), and
     editing `TDR2000.gfx` to `1920,1080` all abort before the menu
     with `TRenderDevice_D3D::EnumCreateDevice FAILED: FindDisplayMode`
     in `dbg.txt` (`SetDisplayMode(640x480x16)` fails). Running inside
     Wine's emulated virtual desktop
     (`explorer /desktop=tdr,1024x768`, `virtualDesktop = "1024x768"`
     default) succeeds and reaches the main menu (`enableVulkan = false`,
     D3D7 via `wined3d`).
  Verified end-to-end via `just debug carmageddon-tdr-2000` (local
  installer): unattended install built and committed the `mkWindowsApp`
  app layer, `ASSETS/options.txt`, `TDR2000.gfx`, and `TDR2000.snd`
  persisted cleanly to `~/.local/share/carmageddon-tdr-2000/config/`,
  and the run exited 0 with no leftover processes or mounts. Still
  untested: gameplay past the main menu and `Save/` persistence.
- **Day of the Tentacle Remastered (Linux, 2016) - verified
  (2026-12-21)**: `gogGame = "day_of_the_tentacle_remastered"`
  (product id `1456922969`), first native GOG Linux binary package in
  this repo (no Wine). `bsdtar --strip-components=2 -xf <sh> -C
  <stage> data/noarch` unpacks the MojoSetup zip cleanly with `rc=0`
  (unlike `unzip`, which returns `rc=1` for the shell-script prefix
  warning). The shipped `game/Dott` binary and bundled
  `game/lib/libfmod.so.8` (`RPATH=$ORIGIN/lib`) are 32-bit x86
  (`i386`, `/lib/ld-linux.so.2`), dynamically linking `libGL.so.1` and
  `dlopen()`ing 32-bit X11 (`libX11`, `libXcursor`, `libXext`,
  `libXinerama`, `libXi`, `libXrandr`, `libXss`, `libXxf86vm`),
  PulseAudio/ALSA (`libpulse`, `libpulse-simple`, `libasound`), and
  `libudev`. Wrapped in `buildFHSEnv` with **`multiArch = true`**
  (required — without `multiArch = true`, `buildFHSEnv` omits
  `/lib/ld-linux.so.2` and `./Dott` fails with `No such file or
  directory`). Keeping `Dott` unpatched in
  `~/.cache/day-of-the-tentacle-remastered-data` avoids baking Nix
  store glibc paths into the cache across GC. Verified live on Wayland
  (COSMIC via XWayland): graphics, audio, input, native
  `~/.local/share/doublefine/dott/{settings.rc,savedata/global.gsv}`
  writes, and clean exit (`rc=0`).
- **Deus Ex: Game of the Year Edition (2000) - verified (2026-12-21)**:
  `gogGame = "deus_ex"` (product id `1207658995`, `--include
  basegame_installers`), silent Inno Setup install
  (`/SP- /SUPPRESSMSGBOXES /VERYSILENT`, `rc=0`, also runs bundled
  DirectX + MSVC2012/2015 redists) into `GOG Games/Deus Ex GOTY`,
  launching `System/DeusEx.exe`. Two first-run display quirks fixed:
  (1) GOG's `DeusEx.ini` ships `GlideDrv.GlideRenderDevice` (nGlide
  2.10) but omits `FirstRun=1100`, so the 2000 video wizard overwrote
  it with stock `D3DDrv.D3DRenderDevice`, which rejects `1920x1080` and
  falls back to `640x350`; (2) nGlide's default `Resolution=By app`
  requests `1024x768`, which fails `NtUserChangeDisplaySettings` (`-2`)
  on single-mode Wayland panels and renders stuck in the top-left
  corner of the `1920x1080` DXVK swapchain. Fixed by pre-seeding
  `[FirstRun] FirstRun=1100` + `1024x768x32` in `winAppInstall` and
  setting `NGLIDE_RESOLUTION=1` (By desktop), `NGLIDE_ASPECT=1` (4:3
  aspect correction), `NGLIDE_REFRESH=1`, and `NGLIDE_SPLASH=0` in
  `winAppRun` (overridable via env). Verified fullscreen on Wayland
  through DXVK (`1920x1080` swapchain), `DeusEx.ini`/`User.ini`
  persisted to `~/.local/share/deus-ex/config/`, clean exit. Gameplay
  past menus and `Save/` persistence not yet exercised.
- **Deus Ex: Revision (GOG DLC) - verified (2026-12-22)**: installs
  base `deus_ex` (`1207658995`) followed by official DLC
  `deus_ex_revision_mod` (`1525634891`) via
  `--include basegame_installers,dlc_installers` (both silent Inno
  Setup `rc=0`; Revision auto-detects `GOG Games/Deus Ex GOTY` from
  GOG's registry key and installs into `Revision/`), launching
  `Revision/System/Revision.exe`. Pre-seeds `Revision.ini` /
  `RevisionUser.ini` from `RevisionDefault.ini` / `RevisionDefUser.ini`
  (with `FirstRun=1100` and `AudioDevice=ALAudio.ALAudioSubsystem` to
  avoid the `RGalaxy.dll` deadlock above) so `fileMap` never creates
  0-byte INIs, and bumps the `1024x768` default to the `xrandr`-detected
  display mode on first run (`sed -i --follow-symlinks`). Verified
  through ~9 min of live gameplay on Wayland at `1920x1080` under DXVK
  (`D3D9Drv`) with saves (`Save0001`/`Save-003` `01_NYC_UNATCOIsland.dxs`)
  and config (`Revision.ini`/`RevisionUser.ini`) persisting to
  `~/.local/share/deus-ex-revision/` and clean exit.
- **Dex (Linux, 2015) - verified (2026-12-22)**: `gogGame = "dex"`
  (product id `1929434313`), native Linux Unity build wrapped in a
  `multiArch` `buildFHSEnv` (same pattern as
  `day-of-the-tentacle-remastered`, no Wine). `bsdtar --strip-components=2
  -xf <sh> -C <stage> data/noarch` unpacks cleanly into
  `~/.cache/dex-data`. Main binary `game/Dex.x86` is 32-bit x86
  (`i386`, `/lib/ld-linux.so.2`), while `GamepadConfigTool.x86_64`
  (launched via `--config`/`-t`) is 64-bit. Unity's optional GTK2
  `ScreenSelector.so` plugin is intentionally left without `gtk2` in
  `multiPkgs` because `gtk2` is marked broken in nixpkgs (scheduled for
  removal before NixOS 27.05) — Unity skips it cleanly and launches
  directly into the game. Verified live on Wayland (COSMIC via
  XWayland) at `1920x1080`, writing native Unity state to
  `~/.config/unity3d/Dreadlocks Ltd/Dex/{prefs,Player.log}` with clean
  exit (`rc=0`).
- **DISTRAINT: Deluxe Edition (2015) - live-tested through save
  creation (2026-12-22)**: `gogGame = "distraint_deluxe_edition"`
  (product id `1180040534`); `lgogdownloader --list=details` confirms
  the English v1.1 single-file installer. The silent install and launch
  of `deluxe/distraintdeluxe.exe` succeeded, and mouse input works in
  the menu. Both `settings.ini` and `savedata.ini` appeared under
  `~/.local/share/distraint/data`, confirming the `%APPDATA%/distraint`
  mapping. Save persistence across launches is confirmed.
- **Dragonsphere (1994) - live-tested through save/resume
  (2026-12-24)**: `gogGame = "dragonsphere"` (product id `1207658927`);
  `lgogdownloader --list=details` confirms the English Linux installer
  `gog_dragonsphere_2.0.0.3.sh` (82,837,504 bytes). `bsdtar
  --strip-components=2` extracts the selected game-data/config payload
  cleanly. The package uses GOG's DOSBox configs with nixpkgs DOSBox
  0.74-3 instead of GOG's bundled binary. Mouse input works in the menu,
  and resuming from an in-game save works. `DRAG000.SAV`, `DRAG001.SAV`,
  and `SAVES.DIR` appeared under `~/.local/share/dragonsphere/saves`;
  `CONFIG.DRA` appeared under `~/.config/dragonsphere`.
- **Dungeons 2 (2015) - native Linux package added and user-live-tested
  (2026-12-24)**: `gogGame = "dungeons_2"` (product id `1436885138`);
  `lgogdownloader --list=details` confirms the English Linux installer
  `gog_dungeons_2_2.0.0.1.sh` (2,621,440,000 bytes). The package
  extracts `data/noarch` and launches GOG's `start.sh` inside a
  multi-arch FHS environment with 32-bit/64-bit SDL2 and graphics/audio
  libraries. The game binary is expected to be `Dungeons2.x86_64` or
  `Dungeons2.x86`; the wrapper finds either and links `savegames/` to
  `~/.local/share/dungeons-2/savegames` per PCGamingWiki. The user reports
  the game launches/plays well and saves resume across launches. That
  mapped directory existed but was empty when inspected afterward, so the
  reported save/resume behavior is recorded, but the exact save path and
  mapping remain independently unconfirmed. The installer is about 2.6 GB.
- **Eschalon: Book I (2007) - native Linux package added, launch
  smoke-tested (2026-12-24); windowed keyboard workaround confirmed
  (2026-12-26)**:
  `gogGame = "eschalon_book_i"` (product id `1207659221`);
  `lgogdownloader --list=details` confirms
  `gog_eschalon_book_i_2.0.0.5.sh` (110,100,480 bytes). The installer was
  downloaded to `/tmp/opencode` for inspection; `bsdtar --strip-components=2`
  extracts `data/noarch` cleanly, with a 32-bit i386
  `game/Eschalon Book I` binary, `start.sh`, and bundled `aoss`/ALSA shim
  libraries. Its direct ELF dependencies include X11, Xxf86vm, GL, GLU,
  FreeType, and libstdc++; it dynamically loads OpenAL. Stock nixpkgs
  OpenAL Soft 1.24.3 segfaulted in `_ZN11SplineTableC2Ev` during
  initialization. `eschalon-book-i/openal-compat.nix` rebuilds the current
  32-bit library with `-mstackrealign -mincoming-stack-boundary=2` and
  adds aliases for the old OpenAL sonames. With this compatibility
  library, a clean extraction and `--help` pass, and the game process
  remained alive for a 20-second launch smoke test. Graphics, audio,
  gameplay, and save persistence are not yet verified. The user reports
  that no keys work on the title screen or after selecting New Game or
  Restore Game, and Alt+Tab is ignored while the game is open, on a
  US/QWERTY layout. The native X11 client runs through XWayland in the
  COSMIC/Wayland session; an `xev` test there receives key events, making
  a general XWayland input failure unlikely. The binary imports
  `XGrabKeyboard`. The user confirmed that changing screen mode to `2`
  (windowed) restores keyboard input. The wrapper now seeds that config
  only if `~/Eschalon Book 1 Saved Games/eschalon.cfg` is absent, preserving
  existing user settings; this package-level change still needs a live
  launch test. The save/config path is documented in `docs/help.txt` but
  not independently verified at runtime.
  Separate older Eschalon reports describe missing number-key input on
  non-US layouts, which does not appear to match this symptom. Upstream
  reports describe separate graphics-related crashes; see
  https://www.gog.com/forum/eschalon_series/linux_crash_on_startup and
  https://github.com/darktjm/stack-shim. The third-party shim is not
  bundled because its license is unclear. Save persistence remains unknown.
- **Fallout (1997) added with the native Fallout Community Edition engine
  (2026-12-28)**: nixpkgs provides `fallout-ce` 1.1.0. The package uses GOG
  id `1440148836` (`fallout_game`), extracts the Windows installer with
  `innoextract --gog` into the engine's XDG data directory, and seeds a
  case-correct `fallout.cfg` for the English GOG assets plus a persistent
  save path and a fullscreen `f1_res.ini` at the detected display resolution
  (via `wayland-info` / `xrandr`, falling back to 1280x720). Nix build passed; a
  30-second Xvfb run downloaded/extracted the GOG data and kept Fallout CE
  running. Gameplay, audio, and keyboard/mouse input remain unverified.
- **Fallout 2 (1998) added with the native Fallout 2 Community Edition
  engine (2026-12-28)**: nixpkgs provides `fallout2-ce` 1.3.0 (patched with
  upstream case-sensitive save/load fix `e770e64a`). The package uses GOG
  id `1440151285` (`fallout_2_game`), extracts the Windows installer with
  `innoextract --gog --exclude-temp` (removing `__redist/`) into
  `~/.local/share/fallout2-ce`, and seeds `fallout2.cfg` (since GOG ships
  its stock config under `__support/app/`) plus a fullscreen `f2_res.ini` at
  the detected display resolution (via `wayland-info` / `xrandr`, falling back
  to 1280x720) when absent. Unlike `fallout-ce`, `fallout2-ce`
  has no `save_path` key and stores saves under `data/SAVEGAME/` inside its
  data directory. Nix build and live CE launch remain to be verified.
  Both CE engines support `SCALE_2X=1` in their resolution INI files for
  2x gameplay scaling (minimum output resolution 1280x960). It does not
  scale the intro MVE movies; upstream confirms `MOVIE_SIZE` is not
  implemented in either engine:
  https://github.com/alexbatalov/fallout1-ce/issues/15

- **Fallout 3: GOTY (GOG) - verified (2026-12-30)**: running
  `setup_fallout_3_1.7.0.3_(12034).exe` under Wine with `/SP- /SUPPRESSMSGBOXES
  /VERYSILENT` exited non-zero during wizard startup (Inno Setup 5.5.7 with
  `tmp/botva2.dll` custom wizard, same family as `rayman-origins`, plus a
  bundled 231 MiB `tmp/dotNetFx35setup.exe` / `dism` redistributable not
  needed by GOG's patched `xlive.dll` build). Switched `winAppInstall` to
  `innoextract --gog` + non-fatal bundled `MSVC2005/vcredist_x86.exe` and
  `directx_Jun2010_redist.exe`, writing `Installed Path` from
  `goggame-1454315831.script` to both WOW6432Node and 64-bit `HKLM\SOFTWARE\
  Bethesda Softworks\Fallout3`, and persisting both
  `Documents/My Games/Fallout3` (`~/.local/share/fallout-3/user-data`) and
  `AppData/Local/Fallout3` (`~/.local/share/fallout-3/local-appdata`).
  The first launch after extraction hung on a black window right after DXVK
  1920x1080 swapchain creation with `wine_qz_graph_w` / `wine_mmdevapi_n` /
  `mmdevapi_midi_n` threads stuck — the exact same Wine 11.0 `mmdevapi` /
  `winealsa.drv` MIDI notification-thread deadlock seen in `rct3` and `dao`.
  Fixed by adding `WINEDLLOVERRIDES="...;winealsa.drv=d"` in `winAppRun`.
  Verified live through ~20 min of gameplay and a follow-up launch: saves
  (`Saves/*.fos`), `FALLOUT.INI`/`FalloutPrefs.ini`/`RendererInfo.txt`, and
  `DLCList.txt`/`plugins.txt` all persist cleanly under
  `~/.local/share/fallout-3/`.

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
- `dragon-age-origins/set-dao-settings.py` (originally a bash script)
  takes generic `Key=Value` args matching `DragonAge.ini`'s own key
  names, rather than a hand-mapped flag per setting (`fullscreen`,
  `fix-video`, etc.) - the flag approach doesn't scale to covering
  every setting in the file. Rewritten from bash to Python specifically
  for this: sed's `/` delimiter breaks on values containing a slash or
  other regex-special character, which a generic by-value-content
  interface would eventually hit.
- Settings scripts (`set-dao-settings.py`, `set-anachronox-settings.py`,
  `set-call-of-cthulhu-dark-corners-of-the-earth-settings.py`)
  live next to their game's `package.nix`, not in `scripts/` (which is
  for repo-wide tooling like `cleanup-failed-runs.sh`), and are built
  into that game's own derivation - `installPhase` installs each as
  `$out/bin/set-<game>-settings` alongside the launcher symlink, with a
  plain `#!/usr/bin/env python3` shebang that `python3` in `buildInputs`
  lets stdenv's `patchShebangs` rewrite to an exact store path. The
  `set-*-settings` justfile recipes run them via `nix shell .#<game> -c
  set-<game>-settings ...` rather than calling the file directly, since
  they're no longer standalone scripts outside the Nix store. The
  Cthulhu script is the odd one out format-wise: it edits the
  UTF-16LE-with-BOM `settings-user.reg` export (package.nix's
  winAppPreRun/winAppPostRun registry persistence) rather than a text
  config, converting `dword:` hex <-> the decimal users type and
  preserving the original encoding/BOM/CRLF byte-for-byte so
  `wine reg import` still accepts it; values stored in `.reg` types
  it doesn't rewrite (`hex:`, ...) are rejected rather than mangled,
  and the encrypted `Options\Configuration.Data` is untouched. It
  also finds the checkout for `--run` by walking up from the script
  and the cwd looking for `flake.nix`, instead of assuming
  `parent.parent` like the older two - an installed copy in the Nix
  store has no `flake.nix` next to it, so `parent.parent` there is a
  store path, not the repo.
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
- Desktop entries (`.desktop` files, for app-launcher menus) are added
  in `flake.nix` via a `mkDesktopEntry` helper (`symlinkJoin` +
  `pkgs.makeDesktopItem`), not in each game's `package.nix` - keeps
  install/run logic separate from this purely cosmetic, uniform-shape
  concern, and matches `flake.nix` already being "the only place that
  wires a game's package to its attribute name" per `AGENTS.md`. Every
  game's icon is the generic `applications-games` placeholder, since
  the GOG installer (and whatever icon it bundles) isn't fetched until
  first run, not at `nix build` time - there's nothing redistributable
  to point `Icon` at yet. The entries only show up in a launcher once
  the package is actually installed into a profile
  (`environment.systemPackages`, `nix profile install`, ...) - `nix
  run`/`nix build` alone don't register anything, since `Exec=` is a
  bare command name relying on `$PATH`.
- `rct2`/`morrowind` got a `useWine ? false` option so their
  `package.nix` can switch from `innoextract` to actually running the
  real installer under Wine (erosanix's `mkWindowsAppNoCC`, same
  pattern as `dao`/`rct3`/`anachronox`) as a fallback in case
  `innoextract` ever misses something. Crucially, Wine is still only
  ever used to produce the data files in that branch - `winAppRun`
  execs the native `openrct2`/`openmw` binary directly (by absolute
  store path, not `$WINE`), never the original Windows `.exe`, same as
  the `useWine = false` branch. Both branches keep the same `$out/bin`
  name (`openrct2`/`openmw`, set via `pname` in the Wine branch) so
  `flake.nix`'s `exec`/`program` wiring doesn't need to know which
  branch is active. The Wine branch is unverified (never run for
  real) - same caution as the `innoextract` path, it searches for an
  anchor file (`rct2.exe`/`Morrowind.esm`) under `$WINEPREFIX/drive_c`
  rather than assuming a fixed installed path.
- `beneath-a-steel-sky` installs its wrapper as
  `$out/bin/beneath-a-steel-sky` rather than `$out/bin/scummvm` (unlike
  `rct2` -> `openrct2` and `morrowind` -> `openmw`), because ScummVM
  hosts many GOG games — naming the wrapper after the engine would make
  multiple ScummVM games collide when installed into the same profile
  and shadow the standalone `scummvm` binary.
