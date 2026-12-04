{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  python3,
  graphicsDriver ? "prefer-wayland",
  cliInstall ? true,
}:
let
  # GOG's product slug for "Anachronox" (product id 1207659012),
  # confirmed via `lgogdownloader --list=details`. Single installer
  # file, no DLC/expansions.
  gogGame = "anachronox";
  installDir = "GOG Games/Anachronox";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "anachronox";
  version = "1.02";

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
  # To use an installer file you already have (e.g. a prior manual GOG
  # download) instead of fetching it again, set ANACHRONOX_INSTALLER_DIR
  # to the directory containing setup_anachronox*.exe; lgogdownloader is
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

    if [ ! -f "$GAME_DIR/anox.exe" ]; then
      if [ -n "''${ANACHRONOX_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $ANACHRONOX_INSTALLER_DIR"
        installer=$(find "$ANACHRONOX_INSTALLER_DIR" -iname 'setup_anachronox*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "ANACHRONOX_INSTALLER_DIR=$ANACHRONOX_INSTALLER_DIR has no setup_anachronox*.exe in it."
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

        # basegame_installers excludes the manual/avatars/concept-art
        # extras - the installer here is a single file, no DLC parts.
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
        installer=$(find "$DL_DIR" -iname 'setup_anachronox*.exe')
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded GOG installer in $DL_DIR"
        fi
      fi

      # Lutris's community install script uses "/silent /nogui" here,
      # on the assumption this GOG release predates Inno Setup - but a
      # real run shows otherwise: the install dir has unins000.ini (an
      # Inno Setup uninstaller artifact) alongside GOG's newer Galaxy
      # Client Technology helper (GCT Setup.exe), so it uses the same
      # Inno Setup switches as DAO/RCT3 after all.
      ${
        if cliInstall then
          ''$WINE "$installer" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$installer" /SP-''
      }
      wineserver -w

      if [ ! -f "$GAME_DIR/anox.exe" ]; then
        fail "Install ran but $GAME_DIR/anox.exe is missing."
      fi
    fi
  '';

  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}"
    gamemoderun $WINE anox.exe "$ARGS"
  '';

  # The game's "fullscreen" is really an old resolution-switch trick
  # (drop the X display to 640x480, open a same-sized window at 0,0)
  # that XWayland doesn't honor properly - the compositor doesn't
  # actually resize, so the window ends up small/mispositioned instead
  # of covering the screen. Wine's native Wayland driver handles
  # fullscreen via real Wayland protocols instead, so prefer it
  # whenever Wayland is available; falls back to x11drv under a plain
  # X11 session (WAYLAND_DISPLAY unset) either way. Override via
  # flake.nix's callPackage call for `anachronox` (valid values: "auto",
  # "wayland", "prefer-wayland" - see erosanix's mkWindowsAppNoCC) if
  # this ever needs to be forced back to "auto" for comparison.
  inherit graphicsDriver;

  # Saves and settings are both written at runtime under anoxdata/SAVE -
  # confirmed via a real run: GLOBAL/settings.cfg (video/audio cvars,
  # e.g. u_vid_fullscreen) and GLOBAL/anoxsave999.sav live next to a
  # per-username subdir (<linux $USER>/settings.cfg, input/camera cvars).
  # Mapping the whole SAVE dir, not just one file, persists both past
  # the ephemeral Wine bottle being torn down.
  fileMap = {
    "$HOME/.local/share/anachronox/save" = "drive_c/${installDir}/anoxdata/SAVE";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    install -Dm755 ${./set-anachronox-settings.py} $out/bin/set-anachronox-settings
    runHook postInstall
  '';

  meta = with lib; {
    description = "Anachronox (GOG), run through Wine";
    homepage = "https://www.gog.com/game/anachronox";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
