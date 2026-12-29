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
  # GOG's product slug for Fallout 3: Game of the Year Edition (id
  # 1454315831). The product is currently delisted, but existing entitlements
  # may still be able to download its offline installers.
  gogGame = "fallout_3_game_of_the_year_edition_game";
  installDir = "GOG Games/Fallout 3";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "fallout-3";
  version = "1.7.0.3";

  wine = wineWow64Packages.stable;
  wineArch = "win64";

  dontUnpack = true;
  buildInputs = [
    lgogdownloader
    xdg-utils
    gamemode
  ];

  # Runs on first launch outside the Nix build sandbox. The English GOG
  # installer consists of one setup executable and two .bin parts.
  winAppInstall = ''
    set -e

    GAME_DIR="$WINEPREFIX/drive_c/${installDir}"
    GAME_EXE="$GAME_DIR/Fallout3.exe"
    LAUNCHER_EXE="$GAME_DIR/FalloutLauncher.exe"
    DL_DIR=""

    cleanup () {
      [ -n "$DL_DIR" ] && rm -rf "$DL_DIR"
      return 0
    }
    trap cleanup EXIT

    fail () {
      echo "$1" >&2
      rm -rf "$_wa_cache_dir/$APP_LAYER_HASH.incomplete" 2>/dev/null || true
      exit 1
    }

    if [ ! -f "$GAME_EXE" ] || [ ! -f "$LAUNCHER_EXE" ]; then
      if [ -n "''${FALLOUT_3_INSTALLER_DIR:-}" ]; then
        echo "Using local Windows installer files from $FALLOUT_3_INSTALLER_DIR"
        installer=$(find "$FALLOUT_3_INSTALLER_DIR" -iname 'setup_fallout_3_1.7.0.3_*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "FALLOUT_3_INSTALLER_DIR=$FALLOUT_3_INSTALLER_DIR has no setup_fallout_3_1.7.0.3_*.exe in it."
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

        # Keep the filter anchored to the GOTY product. Downloading its base
        # installers includes all three English files (setup + two .bin parts).
        ok=0
        for attempt in 1 2 3; do
          if lgogdownloader --download --game "^${gogGame}$" --platform windows --include basegame_installers --directory "$DL_DIR"; then
            ok=1
            break
          fi
          echo "lgogdownloader --download failed (attempt $attempt/3), retrying in 5s..." >&2
          sleep 5
        done

        if [ "$ok" -ne 1 ]; then
          fail "Failed to download the Fallout 3 GOG installer after 3 attempts."
        fi

        # lgogdownloader nests files beneath $DL_DIR/<gamename>/.
        installer=$(find "$DL_DIR" -iname 'setup_fallout_3_1.7.0.3_*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded Fallout 3 installer in $DL_DIR"
        fi
      fi

      if ! ${
        if cliInstall then
          ''$WINE "$installer" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$installer" /SP-''
      }; then
        wineserver -w || true
        fail "The Fallout 3 installer exited with a failure status."
      fi
      wineserver -w

      if [ ! -f "$GAME_EXE" ] || [ ! -f "$LAUNCHER_EXE" ]; then
        fail "Install ran but Fallout3.exe or FalloutLauncher.exe is missing from $GAME_DIR."
      fi
    fi
  '';

  # The launcher creates the game INI files and lets the user choose display
  # settings before starting Fallout3.exe.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}"
    gamemoderun $WINE FalloutLauncher.exe "$ARGS"
  '';

  inherit enableVulkan;

  # Fallout 3 keeps its configuration and saves together under Documents.
  # Keep the host's ~/Documents untouched and persist that game data outside
  # the cached Wine layer.
  enabledWineSymlinks = {
    documents = false;
  };
  fileMap = {
    "$HOME/.local/share/fallout-3/user-data" = "drive_c/users/$USER/Documents/My Games/Fallout3";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "Fallout 3: Game of the Year Edition (GOG), run through Wine";
    homepage = "https://www.gog.com/game/fallout_3_game_of_the_year_edition_game";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
