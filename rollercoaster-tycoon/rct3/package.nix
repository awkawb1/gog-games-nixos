{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  enableVulkan ? true,
  cliInstall ? true,
}:
let
  # GOG's product slug for "RollerCoaster Tycoon 3: Complete Edition"
  # (product id 1207659032), confirmed via `lgogdownloader --list=details`.
  gogGame = "rollercoaster_tycoon_3";
  gamesRoot = "GOG Games";
  # Confirmed via gogdb.org's build manifest for this product - the
  # install root is "GOG Games/RollerCoaster Tycoon 3 Complete Edition".
  # That same manifest only covers asset depots though, not the actual
  # .exe or user-data folders (this build ships as a classic monolithic
  # Inno Setup installer, not Galaxy depot-based), so the executable name
  # and save location below are still unverified against a real install.
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "rollercoaster-tycoon-3";
  version = "complete-edition";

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
  # download) instead of fetching it again, set RCT3_INSTALLER_DIR to the
  # directory containing setup_rollercoaster_tycoon_3*.exe; lgogdownloader
  # is skipped entirely in that case.
  #
  # cliInstall (default true) runs the installer with /SUPPRESSMSGBOXES
  # /VERYSILENT, so the whole install is unattended with no installer
  # GUI. Set to false to watch/click through the installer's own wizard
  # instead - useful for debugging an install gone wrong.
  winAppInstall = ''
    GAMES_ROOT="$WINEPREFIX/drive_c/${gamesRoot}"

    # Detach Wine's default Documents -> $HOME/Documents symlink so the
    # app layer has a real directory there. Keeps ~/Documents untouched
    # and lets fileMap symlink Documents/RCT3 to ~/.local/share without
    # erosanix's map_file leaving RCT3.<uuid> backups inside ~/Documents
    # on every launch.
    if [ -L "$WINEPREFIX/drive_c/users/$USER/Documents" ]; then
      rm "$WINEPREFIX/drive_c/users/$USER/Documents"
      mkdir -p "$WINEPREFIX/drive_c/users/$USER/Documents"
    fi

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

    # Complete Edition bundles both expansions, so RCT3plus.exe (the
    # combined-expansions executable) is expected; RCT3.exe is a fallback
    # in case that assumption is wrong for this installer.
    findGameExe () {
      find "$GAMES_ROOT" -iname 'RCT3plus.exe' 2>/dev/null | head -n1
      find "$GAMES_ROOT" -iname 'RCT3.exe' 2>/dev/null | head -n1
    }

    gameExe=$(findGameExe | head -n1)

    if [ -z "$gameExe" ]; then
      if [ -n "''${RCT3_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $RCT3_INSTALLER_DIR"
        installer=$(find "$RCT3_INSTALLER_DIR" -iname 'setup_rollercoaster_tycoon_3*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "RCT3_INSTALLER_DIR=$RCT3_INSTALLER_DIR has no setup_rollercoaster_tycoon_3*.exe in it."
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

        # basegame_installers excludes extras/soundtrack/manuals - the
        # installer here is a single file, unlike dragon-age-origins's
        # multi-part one.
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
        installer=$(find "$DL_DIR" -iname 'setup_rollercoaster_tycoon_3*.exe')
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

      gameExe=$(findGameExe | head -n1)
      if [ -z "$gameExe" ]; then
        fail "Install ran but no RCT3plus.exe/RCT3.exe was found under $GAMES_ROOT."
      fi
    fi
  '';

  winAppRun = ''
    GAMES_ROOT="$WINEPREFIX/drive_c/${gamesRoot}"
    gameExe=$(find "$GAMES_ROOT" -iname 'RCT3plus.exe' 2>/dev/null | head -n1)
    if [ -z "$gameExe" ]; then
      gameExe=$(find "$GAMES_ROOT" -iname 'RCT3.exe' 2>/dev/null | head -n1)
    fi

    # RCT3's simulation speed is tied to frame rate - uncapped, rides and
    # guests run too fast on modern GPUs. Community Wine installs fix
    # this with a dxvk.conf frame limit; DXVK_FRAME_RATE is the env-var
    # equivalent.
    export DXVK_FRAME_RATE=60

    # Work around a Wine 11.0 mmdevapi/MIDI deadlock on "Collecting
    # Resources": when DirectShow (devenum) calls midiOutGetNumDevs()
    # while loading music/*.wma, mmdevapi opens winealsa.drv as the MIDI
    # driver, finds 0 MIDI devices, and winmm immediately calls
    # CloseDriver -> DRV_FREE -> WaitForSingleObject(notify_thread,
    # INFINITE), hanging forever. Disabling winealsa.drv makes mmdevapi's
    # DriverProc return early without spawning the MIDI notify thread
    # while keeping winepulse.drv active for all game audio.
    export WINEDLLOVERRIDES="''${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}winealsa.drv=d"

    cd "$(dirname "$gameExe")"

    # RCT3's engine has a resource-loading thread-pool race that hangs
    # (often stuck on "Collecting Resources" at some percentage) on
    # systems with more than ~2 logical cores - a known bug in the
    # original 2004 game itself, not Wine, that still affects native
    # Windows on modern multi-core machines. Restricting it to 2 cores
    # (the Linux equivalent of Windows' "Set Affinity" workaround) avoids
    # triggering it.
    gamemoderun taskset -c 0,1 $WINE "$(basename "$gameExe")" "$ARGS"
  '';

  # DXVK; a safe, widely-recommended win for this DX9 game and also what
  # DXVK_FRAME_RATE above relies on. Flip to false for wined3d.
  inherit enableVulkan;

  # Saves (parks/scenarios/coasters) and settings (Options.txt) are both
  # persisted under ~/.local/share/rollercoaster-tycoon-3/ so they survive
  # the ephemeral Wine bottle being torn down. Works cleanly because
  # winAppInstall detaches Wine's default Documents -> ~/Documents symlink.
  fileMap = {
    "$HOME/.local/share/rollercoaster-tycoon-3/saves" = "drive_c/users/$USER/Documents/RCT3";
    "$HOME/.local/share/rollercoaster-tycoon-3/config" = "drive_c/users/$USER/AppData/Roaming/Frontier/RCT3";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "RollerCoaster Tycoon 3: Complete Edition (GOG), run through Wine";
    homepage = "https://www.gog.com/game/rollercoaster_tycoon_3";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
