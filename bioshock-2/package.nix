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
  # GOG's product slug for "BioShock 2" (original, 2010 - not the
  # separate "BioShock 2 Remastered" product), product id
  # 1806891286, confirmed via `lgogdownloader --list=details` and
  # `innoextract --gog-game-id`. Four-part installer (.exe + 3 .bin
  # parts, build 1.5.0.019); Minerva's Den and The Protector Trials
  # DLC are included in the base game files.
  gogGame = "bioshock_2";
  # The real game binary, per GOG's goggame-*.info playTask (path
  # "SP/Builds/Binaries/Bioshock2.exe", workingDir ditto). The
  # 6.5 KiB Bioshock2Launcher.exe next to it is just a stub (the
  # DX9/DX10 chooser PCGamingWiki's "-dx9 shortcut" fix targets) -
  # there is no MP/ folder in this build, multiplayer was stripped
  # from the GOG release, and there is no xlive.dll/GFWL either:
  # the shipped Galaxy.dll/Steam.dll show this build is the
  # Steamworks-based binary GOG adapted, not the GFWL retail one.
  # Install root below is the installer's default, confirmed by a
  # real silent install ("C:\\GOG Games\\BioShock 2\\...").
  installDir = "GOG Games/BioShock 2";
  gameExeRel = "SP/Builds/Binaries/Bioshock2.exe";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "bioshock-2";
  version = "1.5.0.019";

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
  # To use installer files you already have (e.g. a prior manual GOG
  # download) instead of fetching them again, set BIOSHOCK_2_INSTALLER_DIR
  # to the directory containing setup_bioshock_2*.exe and its .bin parts;
  # lgogdownloader is skipped entirely in that case.
  #
  # cliInstall (default true) runs the installer with /SUPPRESSMSGBOXES
  # /VERYSILENT, so the whole install is unattended with no installer
  # GUI. Set to false to watch/click through the installer's own wizard
  # instead - useful for debugging an install gone wrong.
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
      if [ -n "''${BIOSHOCK_2_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $BIOSHOCK_2_INSTALLER_DIR"
        installer=$(find "$BIOSHOCK_2_INSTALLER_DIR" -iname 'setup_bioshock_2*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "BIOSHOCK_2_INSTALLER_DIR=$BIOSHOCK_2_INSTALLER_DIR has no setup_bioshock_2*.exe in it."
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

        # Anchored "^bioshock_2$" on purpose: unanchored, the pattern
        # also matches the separate bioshock_2_remastered_game
        # product. basegame_installers pulls all four parts (.exe +
        # 3 .bin) and excludes extras (manual/soundtrack).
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
        installer=$(find "$DL_DIR" -iname 'setup_bioshock_2*.exe')
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded GOG installer in $DL_DIR"
        fi
      fi

      # NOTE: the installer's [Run] redistributables (DirectX
      # DXSETUP, MSVC2005/2017 in __redist/) are left to the real
      # installer here, unlike rayman-origins where silent install
      # aborts and innoextract + manual redist steps are needed.
      # If a silent run ever turns out to install the game files
      # but skip a runtime the exe needs, run the bundled
      # Support/vcredist_x86.exe / Support/DirectX/DXSETUP.exe
      # (or winetricks equivalents) here instead.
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

  # Launches the real game binary directly, skipping the
  # Bioshock2Launcher.exe stub next to it. The working directory
  # must be the exe's own folder (SP/Builds/Binaries) - the engine
  # resolves its Content/... paths relative to it. Extra game
  # arguments pass through "$ARGS", e.g. `nix run .#bioshock-2 -- -dx9`
  # to force DirectX 9 instead of the default DirectX 10, or
  # `-nointro` to skip the intro videos.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}/SP/Builds/Binaries"
    gamemoderun $WINE Bioshock2.exe "$ARGS"
  '';

  # DXVK; this is a DirectX 9/10 game and DXVK is the safe default
  # for it under Wine (also what Proton runs it with). Flip to
  # false for wined3d.
  inherit enableVulkan;

  # Wine's default Documents -> $HOME/Documents symlink is replaced
  # with a real directory in the app layer (upstream's mechanism,
  # run before winAppInstall), so ~/Documents stays untouched and
  # saves persist to ~/.local/share/bioshock-2/saves instead.
  enabledWineSymlinks = {
    documents = false;
  };

  # Saves live in Documents\Bioshock2\SaveGames (PCGamingWiki) -
  # the "Bioshock2" folder is mapped whole so any sibling state
  # lands in the same persisted place.
  #
  # Settings (*.ini: Bioshock2SP.ini, User.ini, Shared.ini) live in
  # %APPDATA%\Bioshock2Steam\ - PCGamingWiki lists Bioshock2\ for
  # the Windows/GOG build and Bioshock2Steam\ for the Steam build,
  # and this GOG build ships the Steamworks binary
  # (Steam.dll/Galaxy.dll, no GFWL), so it uses the Steam folder.
  # Confirmed by a real run: only Bioshock2Steam\ was written, the
  # Bioshock2\ folder stayed empty and was dropped from this map.
  fileMap = {
    "$HOME/.local/share/bioshock-2/saves" = "drive_c/users/$USER/Documents/Bioshock2";
    "$HOME/.local/share/bioshock-2/config" = "drive_c/users/$USER/AppData/Roaming/Bioshock2Steam";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "BioShock 2 (GOG), run through Wine";
    homepage = "https://www.gog.com/game/bioshock_2";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
