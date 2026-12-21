{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  cliInstall ? true,
  graphicsDriver ? "auto",
  # Size of the emulated Wine virtual desktop the game runs in (see
  # winAppRun). Set to "" via flake.nix's callPackage call to launch
  # plain fullscreen instead.
  virtualDesktop ? "1024x768",
}:
let
  # GOG's product slug for "Carmageddon TDR 2000" (2000, Torus
  # Games), product id 1146738698, confirmed via
  # `lgogdownloader --list=details` and `innoextract --gog-game-id`.
  # Single installer file (setup_carmageddon_tdr2k_1.0_(17943).exe,
  # version 1.0), no separate DLC - The Nosebleed Pack is included
  # in the base game files (PCGamingWiki).
  gogGame = "carmageddon_tdr_2000";
  # The real game binary, per GOG's goggame-*.info playTask (path
  # "TDR2000.exe" at the install root; the plain, "-f" Hi-res and
  # "-s" Advanced Settings tasks all run the same exe). Install
  # root is the installer's default, "GOG Games/Carmageddon
  # TDR2K" (same path as Lutris's GOG install script), confirmed
  # by a real install in a scratch prefix.
  installDir = "GOG Games/Carmageddon TDR2K";
  gameExe = "TDR2000.exe";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "carmageddon-tdr-2000";
  version = "1.0";

  wine = wineWow64Packages.stable;
  wineArch = "win64";

  dontUnpack = true;
  buildInputs = [
    lgogdownloader
    xdg-utils
    gamemode
  ];

  # Runs the first time the launcher is executed (not during `nix build`),
  # so it has network access and isn't constrained by the build sandbox.
  #
  # Login method is chosen with GOG_LOGIN_METHOD=cli|browser (default: cli):
  #   cli     - lgogdownloader's interactive terminal login (may hit a CAPTCHA)
  #   browser - opens your system browser via xdg-open; dodges CAPTCHAs
  #
  # To use an installer file you already have (e.g. a prior manual GOG
  # download) instead of fetching it again, set
  # CARMAGEDDON_TDR_2000_INSTALLER_DIR to the directory containing
  # setup_carmageddon_tdr2k*.exe; lgogdownloader is skipped entirely
  # in that case.
  #
  # cliInstall (default true) runs the installer with
  # /LANG=English /SP- /SUPPRESSMSGBOXES - deliberately NOT
  # /VERYSILENT like dao/rct3: this GOG wizard aborts in silent mode
  # (Inno /LOG shows "Current Page: Welcome" then "Failed to proceed
  # to next wizard page; aborting", EAbort - same failure as
  # rayman-origins). Without /VERYSILENT the wizard window runs but
  # auto-advances unattended to completion (the same switches
  # Lutris's GOG script for this game uses; verified rc=0 in a
  # scratch prefix). Set cliInstall=false to drop to plain /SP-
  # and click through the wizard by hand instead.
  winAppInstall = ''
    GAME_EXE="$WINEPREFIX/drive_c/${installDir}/${gameExe}"

    # mkWindowsApp always commits (caches) this app layer once this
    # script returns, even if it failed - it doesn't check the exit
    # status. So on failure, blow away our own in-progress layer dir
    # first, which makes that commit a no-op and forces a clean retry
    # next run instead of getting stuck on a permanently broken cache.
    fail () {
      echo "$1" >&2
      rm -rf "$_wa_cache_dir/$APP_LAYER_HASH.incomplete" 2>/dev/null || true
      exit 1
    }

    if [ ! -f "$GAME_EXE" ]; then
      if [ -n "''${CARMAGEDDON_TDR_2000_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $CARMAGEDDON_TDR_2000_INSTALLER_DIR"
        installer=$(find "$CARMAGEDDON_TDR_2000_INSTALLER_DIR" -iname 'setup_carmageddon_tdr2k*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "CARMAGEDDON_TDR_2000_INSTALLER_DIR=$CARMAGEDDON_TDR_2000_INSTALLER_DIR has no setup_carmageddon_tdr2k*.exe in it."
        fi
      else
        if ! lgogdownloader --check-login-status >/dev/null 2>&1; then
          case "''${GOG_LOGIN_METHOD:-cli}" in
            browser|gui)
              echo "Not logged in to GOG - opening browser login"
              lgogdownloader --browser-login
              ;;
            *)
              echo "Not logged in to GOG - running CLI login"
              lgogdownloader --login
              ;;
          esac
        fi

        DL_DIR=$(mktemp -d)
        trap 'rm -rf "$DL_DIR"' EXIT

        # Anchored "^carmageddon_tdr_2000$". basegame_installers
        # pulls the single installer file and excludes the manual
        # extra.
        ok=0
        for attempt in 1 2 3; do
          if lgogdownloader --download --game "^${gogGame}$" --include basegame_installers --directory "$DL_DIR"; then
            ok=1
            break
          fi
          echo "lgogdownloader --download failed (attempt $attempt/3), retrying in 5s..." >&2
          sleep 5
        done

        if [ "$ok" -ne 1 ]; then
          fail "Failed to download the GOG installer after 3 attempts."
        fi

        # No -maxdepth: lgogdownloader nests files under a
        # $DL_DIR/<gamename>/ subdirectory.
        installer=$(find "$DL_DIR" -iname 'setup_carmageddon_tdr2k*.exe')
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded GOG installer in $DL_DIR"
        fi
      fi

      # No bundled redistributables ship in app/ (the game's Bink
      # and Miles DLLs are in the install root; Direct3D 7 comes
      # from Wine), so a real install's [Run] entries have nothing
      # extra to reproduce here - confirmed by a scratch install
      # launching to the menu with no winetricks verbs applied.
      ${
        if cliInstall then
          ''$WINE "$installer" /LANG=English /SP- /SUPPRESSMSGBOXES''
        else
          ''$WINE "$installer" /SP-''
      }
      wineserver -w

      if [ ! -f "$GAME_EXE" ]; then
        fail "Install ran but $GAME_EXE is missing."
      fi
    fi
  '';

  # Launches TDR2000.exe directly (GOG's plain playTask). Extra
  # game arguments pass through "$ARGS": `-f` for the Hi-res task,
  # or `-s` for the Advanced Settings launcher (e.g. PCGamingWiki's
  # MIP-filter-none fix for crashes when starting a mission).
  #
  # Runs inside Wine's emulated virtual desktop
  # (`explorer /desktop=tdr,${virtualDesktop}`) by default: on a
  # single-mode display (a Wayland/XWayland laptop panel exposing
  # only its native 1920x1080), a plain launch dies before the menu
  # with TRenderDevice_D3D::EnumCreateDevice FAILED:
  # FindDisplayMode in dbg.txt - the game's Direct3D 7
  # SetDisplayMode(640x480x16) fails. Verified in a scratch prefix
  # that plain, `-f`, gamescope nested at 1024x768 and at 640x480,
  # forced Intel Mesa (DRI_PRIME=0), and editing the stored
  # 640,480,16 mode selection in TDR2000.gfx to 1920,1080 all fail
  # the same way, while the virtual desktop (where mode-setting
  # always succeeds) reaches the main menu. First run there also
  # runs the game's hardware-capabilities probe (about a minute of
  # black screen; if it asks you to pick a rendering device, choose
  # DirectDraw HAL for your GPU) and writes the TDR2000.gfx/.snd
  # device profiles fileMap below persists. Set virtualDesktop = ""
  # via flake.nix's callPackage call for plain fullscreen - on a
  # multi-mode X11 display SetDisplayMode may just work there.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}"
    ${
      if virtualDesktop != "" then
        ''gamemoderun $WINE explorer /desktop=tdr,${virtualDesktop} ${gameExe} "$ARGS"''
      else
        ''gamemoderun $WINE ${gameExe} "$ARGS"''
    }
  '';

  # Direct3D 7 title: DXVK only covers Direct3D 9/10/11, so it has
  # nothing to hook into here - wined3d is the renderer either way
  # (same call as army-men). Flip if that ever changes.
  enableVulkan = false;
  inherit graphicsDriver;

  # Saves live in <install>\Save\ (created at runtime, per
  # PCGamingWiki). Settings are ASSETS\options.txt (also
  # PCGamingWiki; seeded at install time by the installer's
  # support script from its __support template, confirmed in a
  # real install) plus the TDR2000.gfx/TDR2000.snd rendering/audio
  # device profiles the first-run probe writes into the install
  # root - persisting those too spares every fresh layer a re-probe.
  # All mapped as individual files/dirs (erosanix's map_file seeds
  # the persisted copy from the layer copy on first run), since
  # ASSETS\ and the install root themselves ship with the game.
  # dbg.txt is a per-run log and is deliberately not persisted.
  fileMap = {
    "$HOME/.local/share/carmageddon-tdr-2000/save" = "drive_c/${installDir}/Save";
    "$HOME/.local/share/carmageddon-tdr-2000/config/options.txt" = "drive_c/${installDir}/ASSETS/options.txt";
    "$HOME/.local/share/carmageddon-tdr-2000/config/TDR2000.gfx" = "drive_c/${installDir}/TDR2000.gfx";
    "$HOME/.local/share/carmageddon-tdr-2000/config/TDR2000.snd" = "drive_c/${installDir}/TDR2000.snd";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "Carmageddon TDR 2000 (GOG), run through Wine";
    homepage = "https://www.gog.com/game/carmageddon_tdr_2000";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
