{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  cliInstall ? true,
  enableVulkan ? true,
  graphicsDriver ? "auto",
}:
let
  # GOG's product slug for "Deus Ex GOTY Edition" (2000, Ion Storm),
  # product id 1207658995, confirmed via `lgogdownloader --list=details`
  # and `innoextract --gog-game-id`. Single installer file
  # (`setup_deus_ex_goty_1.112fm(revision_1.6.3.0)_(51757).exe`,
  # ~525 MiB). `basegame_installers` pulls only GOTY and excludes the
  # separate ~3.3 GiB Revision DLC (packaged as `deus-ex-revision`).
  gogGame = "deus_ex";
  # Primary playTask in `goggame-1207658995.info`:
  # path "system/DeusEx.exe", workingDir "system" (default install
  # root "GOG Games/Deus Ex GOTY", confirmed in a scratch prefix).
  installDir = "GOG Games/Deus Ex GOTY";
  gameExe = "DeusEx.exe";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "deus-ex";
  version = "1.112fm";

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
  # To use an installer file you already have instead of fetching it again,
  # set DEUS_EX_INSTALLER_DIR to the directory containing
  # setup_deus_ex_goty*.exe; lgogdownloader is skipped entirely in that case.
  #
  # cliInstall (default true) runs the Inno Setup installer silently with
  # /SP- /SUPPRESSMSGBOXES /VERYSILENT (verified rc=0 in a scratch prefix;
  # also runs GOG's bundled DirectX, MSVC2012, and MSVC2015 redistributables).
  # Set cliInstall=false to click through the wizard by hand instead.
  winAppInstall = ''
    GAME_EXE="$WINEPREFIX/drive_c/${installDir}/System/${gameExe}"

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
      if [ -n "''${DEUS_EX_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $DEUS_EX_INSTALLER_DIR"
        installer=$(find "$DEUS_EX_INSTALLER_DIR" -iname 'setup_deus_ex_goty*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "DEUS_EX_INSTALLER_DIR=$DEUS_EX_INSTALLER_DIR has no setup_deus_ex_goty*.exe in it."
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

        # Anchored "^deus_ex$". basegame_installers pulls only GOTY and
        # excludes extras as well as the separate Revision DLC.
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
        installer=$(find "$DL_DIR" -iname 'setup_deus_ex_goty*.exe' | head -n1)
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

      if [ ! -f "$GAME_EXE" ]; then
        fail "Install ran but $GAME_EXE is missing."
      fi

      # GOG's DeusEx.ini ships with GlideDrv.GlideRenderDevice (nGlide
      # 2.10), but omits [FirstRun]/FirstRun=1100 - without it, first
      # launch pops up the 2000 video wizard which overwrites GlideDrv
      # with stock D3DDrv (which falls back to 640x350 on modern
      # widescreen displays). Pre-seed FirstRun=1100 and 1024x768x32 so
      # GOG's nGlide stays active out of the box.
      INI="$WINEPREFIX/drive_c/${installDir}/System/DeusEx.ini"
      sed -i \
        -e 's/^FullscreenViewportX=640\r\?$/FullscreenViewportX=1024\r/' \
        -e 's/^FullscreenViewportY=480\r\?$/FullscreenViewportY=768\r/' \
        -e 's/^FullscreenColorBits=16\r\?$/FullscreenColorBits=32\r/' \
        "$INI"
      if ! grep -q '^FirstRun=' "$INI"; then
        printf '\r\n[FirstRun]\r\nFirstRun=1100\r\n' >> "$INI"
      fi
    fi
  '';

  # Launches System/DeusEx.exe with workingDir System/ (matching
  # goggame-1207658995.info). Extra arguments pass through "$ARGS"
  # (e.g. `-safe` for GOG's Safe Mode playTask).
  #
  # Configure GOG's bundled nGlide 2.10 via its env vars (unless the
  # user explicitly overrides them):
  #   NGLIDE_RESOLUTION=1 - By desktop (renders at native desktop mode
  #     instead of requesting 1024x768, which fails with
  #     NtUserChangeDisplaySettings -2 on single-mode Wayland displays
  #     and leaves the frame stuck in the top-left corner)
  #   NGLIDE_ASPECT=1     - Preserve original 4:3 aspect ratio
  #   NGLIDE_REFRESH=1    - By desktop refresh rate
  #   NGLIDE_SPLASH=0     - Skip the 3dfx splash logo
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}/System"
    export NGLIDE_RESOLUTION="''${NGLIDE_RESOLUTION:-1}"
    export NGLIDE_ASPECT="''${NGLIDE_ASPECT:-1}"
    export NGLIDE_REFRESH="''${NGLIDE_REFRESH:-1}"
    export NGLIDE_SPLASH="''${NGLIDE_SPLASH:-0}"
    gamemoderun $WINE ${gameExe} "$ARGS"
  '';

  # GOG ships nGlide 2.10 (`GlideDrv.GlideRenderDevice` in DeusEx.ini),
  # which renders via Direct3D 9 / Vulkan, so DXVK + Vulkan is enabled
  # by default.
  inherit enableVulkan graphicsDriver;

  # Saves live in <install>\Save\ (`SavePath=..\Save` in DeusEx.ini).
  # Settings and keybinds live in System\DeusEx.ini and System\User.ini
  # (both seeded by the installer). Mapped as individual files/dir so
  # System\'s shipped DLLs/binaries stay in the read-only app layer.
  fileMap = {
    "$HOME/.local/share/deus-ex/save" = "drive_c/${installDir}/Save";
    "$HOME/.local/share/deus-ex/config/DeusEx.ini" = "drive_c/${installDir}/System/DeusEx.ini";
    "$HOME/.local/share/deus-ex/config/User.ini" = "drive_c/${installDir}/System/User.ini";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "Deus Ex: Game of the Year Edition (GOG), run through Wine";
    homepage = "https://www.gog.com/game/deus_ex";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
