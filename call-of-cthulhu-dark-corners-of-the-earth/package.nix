{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  xrandr,
  python3,
  enableVulkan ? true,
  cliInstall ? true,
}:
let
  # GOG's product slug for "Call of Cthulhu: Dark Corners of the
  # Earth" (2006, Headfirst Productions), product id 1189711155,
  # confirmed via `lgogdownloader --list=details`,
  # `innoextract --gog-game-id` and gogdb. Single installer file
  # (setup_call_of_cthulhu_dark_corners_of_the_earth_1.0(a)_(33564).exe,
  # build 1.0(A)), no DLC/expansions.
  gogGame = "call_of_cthulhu_dark_corners_of_the_earth_game";
  # The real game binary, per GOG's goggame-*.info playTask (path
  # "Engine/CoCMainWin32.exe", workingDir "Engine", isPrimary).
  # Engine/CoCDCoTELauncher.exe next to it is only the Settings
  # tool (resolution/render options - it writes the registry
  # settings + encrypted Options file PCGamingWiki lists), so the
  # game is launched directly like dao skips its launcher.
  # Lutris's GOG script puts the install root at "GOG Games/Call
  # of Cthulhu - DCotE"; until a real install here confirms it,
  # the exe is located with find (same approach as rct3) rather
  # than a hardcoded root.
  gameExeRel = "Engine/CoCMainWin32.exe";
  dataDir = "$HOME/.local/share/call-of-cthulhu-dark-corners-of-the-earth";
  # Settings also live in this registry key (PCGamingWiki);
  # exported/imported around each run below (rayman-origins
  # pattern), since erosanix's persistRegistry can't combine
  # with enableVulkan (DXVK) upstream.
  settingsKey = "HKCU\\Software\\Bethesda Softworks\\Call Of Cthulhu DCoTE";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "call-of-cthulhu-dark-corners-of-the-earth";
  version = "1.0a";

  wine = wineWow64Packages.stable;
  wineArch = "win64";

  dontUnpack = true;
  buildInputs = [
    lgogdownloader
    xdg-utils
    gamemode
    xrandr
    python3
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
  # CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR to the
  # directory containing
  # setup_call_of_cthulhu_dark_corners_of_the_earth*.exe;
  # lgogdownloader is skipped entirely in that case.
  #
  # cliInstall (default true) runs the installer with /SUPPRESSMSGBOXES
  # /VERYSILENT, so the whole install is unattended with no installer
  # GUI. Set to false to watch/click through the installer's own wizard
  # instead - useful for debugging an install gone wrong.
  #
  # The installer's bundled [Run] redistributables (.NET Framework
  # 4.0 and DirectX Jun2010 in __redist/, WM9 codecs in
  # Installers/) are left to the real installer. Note Lutris's GOG
  # script additionally installs DirectX Jun2010 and winetricks
  # dotnet472 before running the game installer - if the game or
  # its Settings launcher ever fails for a missing .NET/GDI+
  # runtime under Wine, that's the first thing to reproduce here.
  winAppInstall = ''
    findGameExe () {
      find "$WINEPREFIX/drive_c" -iname 'CoCMainWin32.exe' 2>/dev/null | head -n1
    }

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

    if [ -z "$(findGameExe)" ]; then
      if [ -n "''${CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR"
        installer=$(find "$CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR" -iname 'setup_call_of_cthulhu_dark_corners_of_the_earth*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR=$CALL_OF_CTHULHU_DARK_CORNERS_OF_THE_EARTH_INSTALLER_DIR has no setup_call_of_cthulhu_dark_corners_of_the_earth*.exe in it."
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

        # Anchored "^..._game$" so the pattern can't also match
        # other Call of Cthulhu products. basegame_installers
        # pulls the single installer file and excludes extras.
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
        installer=$(find "$DL_DIR" -iname 'setup_call_of_cthulhu_dark_corners_of_the_earth*.exe')
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded GOG installer in $DL_DIR"
        fi
      fi

      ${
        if cliInstall then
          ''$WINE "$installer" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$installer" /SP-''
      }
      wineserver -w

      if [ -z "$(findGameExe)" ]; then
        fail "Install ran but no CoCMainWin32.exe (${gameExeRel}) was found under $WINEPREFIX/drive_c."
      fi
    fi
  '';

  # Import registry settings exported by the previous run's
  # winAppPostRun, if any (see settingsKey above). Staged through
  # drive_c/windows/temp so `wine reg` only sees plain Windows
  # paths. `|| true`: a persistence failure must never block
  # launching the game.
  winAppPreRun = ''
    DATA_DIR="${dataDir}"
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$DATA_DIR" "$WIN_TEMP"
    if [ -s "$DATA_DIR/settings-user.reg" ]; then
      cp "$DATA_DIR/settings-user.reg" "$WIN_TEMP/dcote-user.reg"
      $WINE reg import "C:\windows\temp\dcote-user.reg" >/dev/null 2>&1 || true
    fi

    # The installer's captured settings default to 800x600, which
    # renders in a corner of a desktop-sized Wine window instead of
    # filling it. While ScreenWidth is still that 800 default, bump
    # the registry resolution to the display's current mode (via
    # xrandr on XWayland/X11); a resolution later chosen in the
    # Settings launcher is left alone. Best-effort (`|| true`
    # throughout): a detection failure must never block launching.
    SETTINGS_KEY='HKCU\Software\Bethesda Softworks\Call Of Cthulhu DCoTE\Settings'
    cur_w=$($WINE reg query "$SETTINGS_KEY" /v ScreenWidth 2>/dev/null | grep -o '0x[0-9a-fA-F]*' | head -n1)
    if [ "$cur_w" = "0x320" ]; then
      read -r det_w det_h <<EOF
$(xrandr --current 2>/dev/null | sed -n 's/.*current \([0-9]*\) x \([0-9]*\).*/\1 \2/p' | head -n1)
EOF
      if [ -n "$det_w" ] && [ -n "$det_h" ] && [ "$det_w" != "800" ]; then
        echo "Setting game resolution to ''${det_w}x''${det_h} (detected display mode; was 800x600 default)"
        $WINE reg add "$SETTINGS_KEY" /v ScreenWidth /t REG_DWORD /d "$det_w" /f >/dev/null 2>&1 || true
        $WINE reg add "$SETTINGS_KEY" /v ScreenHeight /t REG_DWORD /d "$det_h" /f >/dev/null 2>&1 || true
      fi
    fi
  '';

  # Launches the real game binary directly, skipping the
  # CoCDCoTELauncher.exe Settings tool next to it. The working
  # directory must be the exe's own folder (Engine) - the engine
  # resolves its data paths relative to it.
  winAppRun = ''
    gameExe=$(find "$WINEPREFIX/drive_c" -iname 'CoCMainWin32.exe' 2>/dev/null | head -n1)
    cd "$(dirname "$gameExe")"

    # Wine 11.0's builtin wmvcore.dll delay-loads the unimplemented
    # winegstreamer_create_wm_sync_reader when the game plays its WMV
    # intros, aborting CoCMainWin32.exe before the menu. Disabling
    # wmvcore makes the ASF reader fail gracefully instead, so the
    # game skips the WMV intros/cutscenes and reaches the menu.
    export WINEDLLOVERRIDES="''${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}wmvcore=d"

    # The game is unstable above 60 FPS (PCGamingWiki: basement
    # stairs crash in the prologue, hung-woman room glitch,
    # Hogg's Office bookcase crash - all frame-rate dependent;
    # Lutris's GOG script likewise caps at 60). GOG's build has
    # proper Vsync, but DXVK_FRAME_RATE guarantees the cap
    # regardless of the in-game setting or display refresh rate.
    export DXVK_FRAME_RATE=60

    gamemoderun $WINE "$(basename "$gameExe")" "$ARGS"
  '';

  # Export registry settings for the next run (see winAppPreRun).
  # All commands are `|| true`: a persistence failure must never
  # block launching the game.
  winAppPostRun = ''
    DATA_DIR="${dataDir}"
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$DATA_DIR" "$WIN_TEMP"
    if $WINE reg query '${settingsKey}' >/dev/null 2>&1; then
      $WINE reg export '${settingsKey}' 'C:\windows\temp\dcote-user.reg' /y >/dev/null 2>&1 || true
      if [ -f "$WIN_TEMP/dcote-user.reg" ]; then
        cp "$WIN_TEMP/dcote-user.reg" "$DATA_DIR/settings-user.reg"
      fi
    fi
    wineserver -w >/dev/null 2>&1 || true
  '';

  # DXVK; this is a DirectX 9 game and DXVK is the safe default
  # for it under Wine (also what Proton runs it with, and what
  # DXVK_FRAME_RATE above relies on). Flip to false for wined3d.
  inherit enableVulkan;

  # Wine's default Documents -> $HOME/Documents symlink is replaced
  # with a real directory in the app layer (upstream's mechanism,
  # run before winAppInstall), so ~/Documents stays untouched and
  # saves persist instead. Both saves (Documents\Bethesda\Call of
  # Cthulhu\ - save files at its root, per PCGamingWiki) and the
  # encrypted Options config (its Options\ subdirectory) live
  # under this one folder, so it is mapped whole to
  # ~/.local/share/call-of-cthulhu-dark-corners-of-the-earth/,
  # same shape as bioshock-2's saves mapping.
  enabledWineSymlinks = {
    documents = false;
  };

  fileMap = {
    "${dataDir}" = "drive_c/users/$USER/Documents/Bethesda/Call of Cthulhu";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    install -Dm755 ${./set-call-of-cthulhu-dark-corners-of-the-earth-settings.py} $out/bin/set-call-of-cthulhu-dark-corners-of-the-earth-settings
    runHook postInstall
  '';

  meta = with lib; {
    description = "Call of Cthulhu: Dark Corners of the Earth (GOG), run through Wine";
    homepage = "https://www.gog.com/game/call_of_cthulhu_dark_corners_of_the_earth";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
