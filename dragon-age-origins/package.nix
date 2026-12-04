{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  python3,
  enableVulkan ? true,
  cliInstall ? true,
}:
let
  # GOG's product slug for "Dragon Age: Origins". The Ultimate Edition
  # is the same GOG product id - owning it just unlocks the DLC that
  # lgogdownloader will pull down alongside the base installer.
  gogGame = "dragon_age_origins";
  installDir = "GOG Games/Dragon Age Origins";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "dragon-age-origins";
  version = "ultimate-edition";

  wine = wineWow64Packages.stable;
  wineArch = "win64";

  dontUnpack = true;
  buildInputs = [
    lgogdownloader
    xdg-utils
    gamemode
    python3
  ];

  # Runs the first time the launcher is executed (not during `nix build`),
  # so it has network access and isn't constrained by the build sandbox.
  #
  # Login method is chosen with GOG_LOGIN_METHOD=cli|browser (default: cli):
  #   cli     - lgogdownloader's interactive terminal login (may hit a CAPTCHA)
  #   browser - opens your system browser via xdg-open; dodges CAPTCHAs
  #
  # To use installer files you already have (e.g. a prior manual GOG
  # download) instead of fetching them again, set DAO_INSTALLER_DIR to the
  # directory containing the setup_dragon_age_origins*.exe and its .bin
  # parts; lgogdownloader is skipped entirely in that case.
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

    if [ ! -f "$GAME_DIR/DAOriginsLauncher.exe" ]; then
      if [ -n "''${DAO_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $DAO_INSTALLER_DIR"
        installer=$(find "$DAO_INSTALLER_DIR" -iname 'setup_dragon_age_origins*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "DAO_INSTALLER_DIR=$DAO_INSTALLER_DIR has no setup_dragon_age_origins*.exe in it."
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

        # GOG lists this product's installer as 7 parts (1 .exe + 6 .bin
        # chunks) under these fileids. Downloading by explicit fileid,
        # rather than "--download --game", avoids also pulling GOG's
        # separate ~19GB "(Classic)" build of the same game and avoids
        # ambiguity about which .exe to run afterwards.
        # Each entry needs its own "gamename/" prefix - lgogdownloader
        # rejects "gamename/id1,id2,id3" with "could not find separator".
        fileids="${gogGame}/en1installer0,${gogGame}/en1installer1,${gogGame}/en1installer2,${gogGame}/en1installer3,${gogGame}/en1installer4,${gogGame}/en1installer5,${gogGame}/en1installer6"

        ok=0
        for attempt in 1 2 3; do
          if lgogdownloader --download-file "$fileids" --directory "$DL_DIR"; then
            ok=1
            break
          fi
          echo "lgogdownloader --download-file failed (attempt $attempt/3), retrying in 5s..." >&2
          sleep 5
        done

        if [ "$ok" -ne 1 ]; then
          fail "Failed to download the GOG installer after 3 attempts."
        fi

        # No -maxdepth: --download-file still nests files under a
        # $DL_DIR/<gamename>/ subdirectory despite its docs claiming it
        # ignores subdir options.
        installer=$(find "$DL_DIR" -iname 'setup_dragon_age_origins*.exe')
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

      if [ ! -f "$GAME_DIR/DAOriginsLauncher.exe" ]; then
        fail "Install ran but $GAME_DIR/DAOriginsLauncher.exe is missing."
      fi
    fi

    winetricks -q physx
  '';

  # Launches the real game binary directly, skipping DAOriginsLauncher.exe
  # (the top-level launcher) - a known-buggy GUI under Wine that also
  # pulls in DAUpdater.exe (phones home for patches). Run
  # bin_ship/DAOriginsConfig.exe separately if you need to change
  # graphics settings the launcher would otherwise expose.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}/bin_ship"
    gamemoderun $WINE DAOrigins.exe "$ARGS"
  '';

  # DXVK; the Lutris community install doesn't use it, but it's a safe,
  # widely-recommended win for this DX9 game. Flip to false for wined3d.
  inherit enableVulkan;

  # Saves/settings are written at runtime into the ephemeral Wine
  # bottle and would otherwise be discarded when the game exits.
  fileMap = {
    "$HOME/.local/share/dragon-age-origins/saves" = "drive_c/users/$USER/Documents/BioWare/Dragon Age";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    install -Dm755 ${./set-dao-settings.py} $out/bin/set-dao-settings
    runHook postInstall
  '';

  meta = with lib; {
    description = "Dragon Age: Origins - Ultimate Edition (GOG), run through Wine";
    homepage = "https://www.gog.com/game/dragon_age_origins";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
