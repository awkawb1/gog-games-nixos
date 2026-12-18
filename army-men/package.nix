{
  lib,
  erosanixLib,
  fetchzip,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  useCncDdraw ? true,
  graphicsDriver ? "auto",
  cliInstall ? true,
}:
let
  # GOG's product slug for "Army Men" (1998, product id 1337763972),
  # confirmed via `lgogdownloader --list=details`. Single installer
  # file (setup_army_men_2.0.0.6.exe, game build 1.2 gog-6), no
  # DLC/expansions.
  gogGame = "army_men";
  installDir = "GOG Games/Army Men";
  gameExe = "Armymen.exe";
  dataDir = "$HOME/.local/share/army-men";

  # Open-source DirectDraw wrapper (https://github.com/FunkyFr3sh/cnc-ddraw)
  # that fixes 8-bit paletted DirectDraw color corruption, scales the
  # game's fixed 640x480 output to modern Wayland/X11 displays while
  # preserving aspect ratio, and enforces single-CPU affinity (matching
  # GOG's Windows-only goggame_win8.sdb shims, which Wine ignores).
  cncDdraw = fetchzip {
    url = "https://github.com/FunkyFr3sh/cnc-ddraw/releases/download/v7.1.0.0/cnc-ddraw.zip";
    stripRoot = false;
    hash = "sha256-BGZ+7wsreutuKDdp6IjszIAHJyuxDjbor0O3Z3xDy2Q=";
  };
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "army-men";
  version = "1.2";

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
  # download) instead of fetching it again, set ARMY_MEN_INSTALLER_DIR
  # to the directory containing setup_army_men*.exe; lgogdownloader is
  # skipped entirely in that case.
  #
  # cliInstall (default true) runs the installer with /SUPPRESSMSGBOXES
  # /VERYSILENT, so the whole install is unattended with no installer
  # GUI. Set to false to watch/click through the installer's own wizard
  # instead - useful for debugging an install gone wrong.
  winAppInstall = ''
    GAME_DIR="$WINEPREFIX/drive_c/${installDir}"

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

    if [ ! -f "$GAME_DIR/${gameExe}" ]; then
      if [ -n "''${ARMY_MEN_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $ARMY_MEN_INSTALLER_DIR"
        installer=$(find "$ARMY_MEN_INSTALLER_DIR" -iname 'setup_army_men*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "ARMY_MEN_INSTALLER_DIR=$ARMY_MEN_INSTALLER_DIR has no setup_army_men*.exe in it."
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

        # basegame_installers excludes the PDF manual extra - the
        # installer here is a single file, no DLC parts.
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
        installer=$(find "$DL_DIR" -iname 'setup_army_men*.exe')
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

      if [ ! -f "$GAME_DIR/${gameExe}" ]; then
        fail "Install ran but $GAME_DIR/${gameExe} is missing."
      fi
    fi

    ${lib.optionalString useCncDdraw ''
      # Install cnc-ddraw alongside Armymen.exe. Its default ddraw.ini
      # is tuned for modern displays (aspect-ratio-preserving fullscreen
      # over OpenGL, plus an [Armymen] section matching cnc-ddraw's own
      # presets for Army Men 2 / Toys in Space / Air Tactics so Smacker
      # cutscenes and menus keep redrawing cleanly).
      #
      # Armymen.exe reads DirectInput SysMouse (DISCL_EXCLUSIVE) to track
      # its own 640x480 software cursor (cursor.bmp) and posts already-
      # 640x480 WM_MOUSEMOVE/WM_LBUTTON* messages to its own window via
      # PostMessageA. Under cnc-ddraw's defaults:
      # - fake_WndProc subtracts the pillarbox offset (x_adjust) and
      #   multiplies by unscale_x/y on those already-640x480 messages;
      #   lock_mouse_top_left=true sets x_adjust=y_adjust=0 and
      #   adjmouse=false so they pass through 1:1 unmodified.
      # - cnc-ddraw's dinput hook downgrades DISCL_EXCLUSIVE to
      #   DISCL_NONEXCLUSIVE, causing Wine to keep sending legacy OS
      #   WM_MOUSEMOVE/click messages at the desynced hidden OS cursor
      #   position; no_dinput_hook=true preserves DISCL_EXCLUSIVE so Wine
      #   sets RIDEV_NOLEGACY and suppresses those conflicting OS events.
      cp -f "${cncDdraw}/ddraw.dll" "$GAME_DIR/ddraw.dll"
      cp -f "${cncDdraw}/cnc-ddraw config.exe" "$GAME_DIR/cnc-ddraw config.exe"
      cp -rf "${cncDdraw}/Shaders" "$GAME_DIR/Shaders"
      chmod -R u+w "$GAME_DIR/ddraw.dll" "$GAME_DIR/cnc-ddraw config.exe" "$GAME_DIR/Shaders"

      sed \
        -e 's/^fullscreen=false/fullscreen=true/' \
        -e 's/^maintas=false/maintas=true/' \
        -e 's/^renderer=auto/renderer=opengl/' \
        "${cncDdraw}/ddraw.ini" > "$GAME_DIR/ddraw.ini"
      cat >> "$GAME_DIR/ddraw.ini" <<'EOF'

; Army Men (1998)
[Armymen]
maxfps=60
maxgameticks=120
minfps=-1
lock_mouse_top_left=true
no_dinput_hook=true
EOF
    ''}
  '';

  # Campaign progress, player profiles, and audio/gameplay options live
  # in the Windows registry (Software\The 3DO Company\Army Men), while
  # custom key/joystick bindings live in custom.cfg / joystick.cfg inside
  # the install dir (and cnc-ddraw's config in ddraw.ini). Export/import
  # all of them around each run so they survive the ephemeral Wine bottle
  # being torn down. Registry .reg files are staged through
  # drive_c/windows/temp so `wine reg` only sees plain Windows paths. All
  # commands are `|| true`: a persistence failure must never block launch.
  winAppPreRun = ''
    DATA_DIR="${dataDir}"
    GAME_DIR="$WINEPREFIX/drive_c/${installDir}"
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$DATA_DIR/config" "$WIN_TEMP"

    for part in user system; do
      if [ -s "$DATA_DIR/settings-$part.reg" ]; then
        cp "$DATA_DIR/settings-$part.reg" "$WIN_TEMP/armymen-$part.reg"
        $WINE reg import "C:\windows\temp\armymen-$part.reg" >/dev/null 2>&1 || true
      fi
    done

    for cfg in custom.cfg joystick.cfg; do
      if [ -f "$DATA_DIR/config/$cfg" ]; then
        cp -f "$DATA_DIR/config/$cfg" "$GAME_DIR/$cfg" || true
      fi
    done

    ${lib.optionalString useCncDdraw ''
      if [ -f "$DATA_DIR/ddraw.ini" ]; then
        cp -f "$DATA_DIR/ddraw.ini" "$GAME_DIR/ddraw.ini" || true
      elif [ -f "$GAME_DIR/ddraw.ini" ]; then
        cp -f "$GAME_DIR/ddraw.ini" "$DATA_DIR/ddraw.ini" || true
      fi
    ''}
  '';

  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}"

    ${lib.optionalString useCncDdraw ''
      # Force Wine to load the local cnc-ddraw ddraw.dll rather than its
      # built-in DirectDraw implementation.
      export WINEDLLOVERRIDES="''${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}ddraw=n,b"
    ''}

    # GOG's Windows compatibility database (goggame_win7.sdb /
    # goggame_win8.sdb) enables SingleProcAffinity on Armymen.exe, which
    # Wine does not apply. Pin to a single core via taskset so this holds
    # even if cnc-ddraw's own singlecpu setting is disabled.
    gamemoderun taskset -c 0 $WINE "${gameExe}" "$ARGS"
  '';

  winAppPostRun = ''
    DATA_DIR="${dataDir}"
    GAME_DIR="$WINEPREFIX/drive_c/${installDir}"
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$DATA_DIR/config" "$WIN_TEMP"

    if $WINE reg query 'HKCU\Software\The 3DO Company\Army Men' >/dev/null 2>&1; then
      $WINE reg export 'HKCU\Software\The 3DO Company\Army Men' 'C:\windows\temp\armymen-user.reg' /y >/dev/null 2>&1 || true
      if [ -f "$WIN_TEMP/armymen-user.reg" ]; then
        cp "$WIN_TEMP/armymen-user.reg" "$DATA_DIR/settings-user.reg" || true
      fi
    fi
    if $WINE reg query 'HKLM\SOFTWARE\WOW6432Node\The 3DO Company\Army Men' >/dev/null 2>&1; then
      $WINE reg export 'HKLM\SOFTWARE\WOW6432Node\The 3DO Company\Army Men' 'C:\windows\temp\armymen-system.reg' /y >/dev/null 2>&1 || true
      if [ -f "$WIN_TEMP/armymen-system.reg" ]; then
        cp "$WIN_TEMP/armymen-system.reg" "$DATA_DIR/settings-system.reg" || true
      fi
    fi

    for cfg in custom.cfg joystick.cfg; do
      if [ -f "$GAME_DIR/$cfg" ]; then
        cp -f "$GAME_DIR/$cfg" "$DATA_DIR/config/$cfg" || true
      fi
    done

    ${lib.optionalString useCncDdraw ''
      if [ -f "$GAME_DIR/ddraw.ini" ]; then
        cp -f "$GAME_DIR/ddraw.ini" "$DATA_DIR/ddraw.ini" || true
      fi
    ''}

    wineserver -w >/dev/null 2>&1 || true
  '';

  # DirectDraw 5 game wrapped by cnc-ddraw over OpenGL (no Direct3D 8/9/11
  # needed), so DXVK is unnecessary.
  enableVulkan = false;
  inherit graphicsDriver;

  # Saved games live in SaveGames/ inside the install dir; map it so
  # saves survive the ephemeral Wine bottle being torn down.
  fileMap = {
    "$HOME/.local/share/army-men/saves" = "drive_c/${installDir}/SaveGames";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "Army Men (GOG), run through Wine";
    homepage = "https://www.gog.com/game/army_men";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
