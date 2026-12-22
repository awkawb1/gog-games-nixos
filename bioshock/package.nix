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
  # GOG's product slug for the original BioShock (2007), product id
  # 2022341186. This is not the separate BioShock Remastered product.
  # The anchored download filter below avoids matching that product.
  gogGame = "bioshock";
  installDir = "GOG Games/BioShock";
  gameExeRel = "Builds/Release/Bioshock.exe";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "bioshock";
  version = "1.1";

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
  # To use installer files you already have instead of fetching them,
  # set BIOSHOCK_INSTALLER_DIR to the directory containing the original
  # setup_bioshock_*.exe and all its .bin parts.
  #
  # cliInstall (default true) runs the installer unattended. Set to
  # false to watch/click through the installer's own wizard instead.
  winAppInstall = ''
    GAME_EXE="$WINEPREFIX/drive_c/${installDir}/${gameExeRel}"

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
      if [ -n "''${BIOSHOCK_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $BIOSHOCK_INSTALLER_DIR"
        # Match the original game's 1.x version pattern; don't select a
        # BioShock 2 or Remastered installer from a shared directory.
        installer=$(find "$BIOSHOCK_INSTALLER_DIR" -iname 'setup_bioshock_1.[0-9]*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "BIOSHOCK_INSTALLER_DIR=$BIOSHOCK_INSTALLER_DIR has no original BioShock setup_bioshock_1.x installer in it."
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

        # Keep the filter anchored: it must select the original `bioshock`
        # product, not any similarly named Remastered product.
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
        installer=$(find "$DL_DIR" -iname 'setup_bioshock_1.[0-9]*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "Could not find the original BioShock installer in $DL_DIR"
        fi
      fi

      ${
        if cliInstall then
          ''$WINE "$installer" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$installer" /SP-''
      }
      wineserver -w

      if [ ! -f "$GAME_EXE" ]; then
        fail "Install ran but $GAME_EXE is missing."
      fi
    fi
  '';

  # Launch the game directly. Its working directory is the folder
  # containing Bioshock.exe; extra arguments pass through "$ARGS", e.g.
  # `nix run .#bioshock -- -nointro` to skip the intro videos.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}/Builds/Release"
    gamemoderun $WINE Bioshock.exe "$ARGS"
  '';

  # The game supports DirectX 9 and 10; DXVK is enabled by default.
  inherit enableVulkan;

  # Save games live in Documents\Bioshock\SaveGames and settings live
  # in %APPDATA%\Bioshock. Keep the host's ~/Documents untouched and
  # persist both directories outside the cached Wine layer.
  enabledWineSymlinks = {
    documents = false;
  };
  fileMap = {
    "$HOME/.local/share/bioshock/saves" = "drive_c/users/$USER/Documents/Bioshock";
    "$HOME/.local/share/bioshock/config" = "drive_c/users/$USER/AppData/Roaming/Bioshock";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "BioShock (original, not Remastered) (GOG), run through Wine";
    homepage = "https://www.gog.com/game/bioshock";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
