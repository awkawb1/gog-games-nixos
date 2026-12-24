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
  # GOG's product slug for DISTRAINT: Deluxe Edition (product id
  # 1180040534), confirmed via lgogdownloader --list=details. The game
  # has one English v1.1 installer:
  # setup_distraint_deluxe_edition_1.1_(45329).exe.
  gogGame = "distraint_deluxe_edition";
  installDir = "GOG Games/DISTRAINT Deluxe Edition";
  gameExeRel = "deluxe/distraintdeluxe.exe";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "distraint";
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
  # To use the installer file you already have instead of fetching it,
  # set DISTRAINT_INSTALLER_DIR to the directory containing
  # setup_distraint_deluxe_edition_1.1_(45329).exe.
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
      if [ -n "''${DISTRAINT_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $DISTRAINT_INSTALLER_DIR"
        installer=$(find "$DISTRAINT_INSTALLER_DIR" -iname 'setup_distraint_deluxe_edition_*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "DISTRAINT_INSTALLER_DIR=$DISTRAINT_INSTALLER_DIR has no setup_distraint_deluxe_edition_*.exe in it."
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

        # Anchor the product slug so this only downloads DISTRAINT:
        # Deluxe Edition. basegame_installers pulls its single installer.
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
        installer=$(find "$DL_DIR" -iname 'setup_distraint_deluxe_edition_*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded DISTRAINT installer in $DL_DIR"
        fi
      fi

      ${
        if cliInstall then
          ''$WINE "$installer" /LANG=English /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$installer" /LANG=English /SP-''
      }
      wineserver -w

      if [ ! -f "$GAME_EXE" ]; then
        fail "Install ran but $GAME_EXE is missing."
      fi
    fi
  '';

  # Launch the Deluxe Edition binary from its own directory; this keeps
  # its relative asset paths rooted correctly. Extra arguments pass through.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}/deluxe"
    gamemoderun $WINE distraintdeluxe.exe "$ARGS"
  '';

  # The game uses DirectX; DXVK is enabled by default, with wined3d
  # available as an override.
  inherit enableVulkan;

  # PCGamingWiki lists both savedata.ini and settings.ini under
  # %APPDATA%\distraint. Persist the whole directory outside the Wine
  # layer so saves and settings survive package rebuilds and store GC.
  fileMap = {
    "$HOME/.local/share/distraint/data" = "drive_c/users/$USER/AppData/Roaming/distraint";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "DISTRAINT: Deluxe Edition (GOG), run through Wine";
    homepage = "https://www.gog.com/game/distraint_deluxe_edition";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
