{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  innoextract,
  xdg-utils,
  gamemode,
  enableVulkan ? true,
  # UI language, stored in the registry at install time (see
  # winAppInstall). Values per PCGamingWiki's "Changing language"
  # section: 0=English, 1=French, 2=Japanese, 3=German, 4=Spanish,
  # 5=Italian, 8=Portuguese, 10=Polish, 11=Russian, 12=Dutch,
  # 13=Czech, 14=Hungarian.
  language ? 0,
}:
assert builtins.elem language [
  0
  1
  2
  3
  4
  5
  8
  10
  11
  12
  13
  14
];
let
  # GOG's product slug for "Rayman Origins" (product id 1207659234),
  # confirmed via `lgogdownloader --list=details`. Two-part installer
  # (en1installer0 .exe + en1installer1 .bin, game build 1.0.32504 =
  # patch 1.02), no DLC/expansions.
  gogGame = "rayman_origins";
  # Install root and executable name per Lutris's GOG install script
  # for this game and PlayOnLinux's GOG script (both: "GOG Games/
  # Rayman Origins/Rayman Origins.exe").
  installDir = "GOG Games/Rayman Origins";
  gameExe = "Rayman Origins.exe";
  # Settings (resolution, volume, controls) live in the registry
  # (HKCU\Software\Ubisoft\RaymanOrigins) rather than in files, and
  # the language in HKLM\...\RaymanOrigins\Settings - see
  # winAppPreRun/winAppPostRun below for how they're persisted past
  # the ephemeral Wine bottle.
  regDir = "$HOME/.local/share/rayman-origins";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "rayman-origins";
  version = "1.02";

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
  # download) instead of fetching them again, set
  # RAYMAN_ORIGINS_INSTALLER_DIR to the directory containing
  # setup_rayman_origins*.exe and its -1.bin part (both parts must sit
  # in the same directory); lgogdownloader is skipped entirely then.
  #
  # The installer is unpacked with innoextract rather than run under
  # Wine: this GOG build's installer aborts in silent mode
  # (/SILENT and /VERYSILENT alike - Inno's /LOG shows "Current
  # Page: Welcome" then "Failed to proceed to next wizard page;
  # aborting", EAbort) before installing anything, so the usual
  # unattended switches used by dao/rct3 can't work here. The
  # wizard only proceeds when clicked through interactively.
  # innoextract skips the installer's [Run] entries, so the parts
  # of a real install that matter are reproduced below: the bundled
  # MSVC 2008 and DirectX Jun2010 redistributables are run under
  # Wine, the language registry value language_setup.exe would
  # write is written directly, and winetricks xact provides native
  # XACT for sound (as in Lutris's GOG script for this game).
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
      EXTRACT_DIR=$(mktemp -d)
      DL_DIR=""
      trap 'rm -rf "$DL_DIR" "$EXTRACT_DIR"' EXIT

      if [ -n "''${RAYMAN_ORIGINS_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $RAYMAN_ORIGINS_INSTALLER_DIR"
        installer=$(find "$RAYMAN_ORIGINS_INSTALLER_DIR" -iname 'setup_rayman_origins*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "RAYMAN_ORIGINS_INSTALLER_DIR=$RAYMAN_ORIGINS_INSTALLER_DIR has no setup_rayman_origins*.exe in it."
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

        # basegame_installers excludes the manual/soundtrack/artwork
        # extras - both parts of the two-part installer are included.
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
        installer=$(find "$DL_DIR" -iname 'setup_rayman_origins*.exe')
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded GOG installer in $DL_DIR"
        fi
      fi

      # Extract (not run) the installer - see the rationale above
      # winAppInstall. --gog handles GOG's layout; extraction
      # produces app/ (the game files) and tmp/ (the bundled
      # redistributables) under the destination.
      if ! ${innoextract}/bin/innoextract --progress --gog -d "$EXTRACT_DIR" "$installer"; then
        fail "innoextract failed to unpack $installer."
      fi

      mkdir -p "$(dirname "$GAME_DIR")"
      if [ -d "$GAME_DIR" ]; then
        rm -rf "$GAME_DIR"
      fi
      mv "$EXTRACT_DIR/app" "$GAME_DIR"

      if [ ! -f "$GAME_DIR/${gameExe}" ]; then
        fail "Extraction ran but $GAME_DIR/${gameExe} is missing."
      fi

      # Run the redistributables a real install would have run from
      # its [Run] entries (tmp/ in the extraction). Failure is
      # warned about rather than fatal: Wine ships built-in versions
      # of these runtimes, and DXVK covers Direct3D itself.
      if ! $WINE "$EXTRACT_DIR/tmp/MSVC2008/vcredist_x86.exe" /q /norestart; then
        echo "Warning: MSVC 2008 redistributable install failed; continuing with Wine's built-in runtime." >&2
      fi
      wineserver -w
      if ! $WINE "$EXTRACT_DIR/tmp/directx_Jun2010_redist.exe" /silent; then
        echo "Warning: DirectX Jun2010 redistributable install failed; continuing with Wine's built-in DLLs." >&2
      fi
      wineserver -w
    fi

    # The installer ships all languages in one build; on Windows the
    # choice is made afterwards with language_setup.exe in the install
    # dir. Reproduce its effect non-interactively by writing the same
    # registry value it writes (HKLM\SOFTWARE\Wow6432Node\Ubisoft\
    # RaymanOrigins\Settings\Language, per PCGamingWiki) - addressed
    # via the explicit WOW6432Node path because $WINE reg here is the
    # 64-bit binary, whose HKLM\SOFTWARE view is not the one the
    # 32-bit game reads. Value comes from the `language` argument.
    $WINE reg add 'HKLM\SOFTWARE\WOW6432Node\Ubisoft\RaymanOrigins\Settings' /v Language /t REG_DWORD /d ${toString language} /f
    wineserver -w

    # Lutris's GOG install script calls for native XACT for sound;
    # without it the game can fail with "Sound driver failed to
    # initialize" (see PCGamingWiki's Linux notes on 64-bit prefixes).
    winetricks -q xact
  '';

  # Settings live in the registry, not files, so fileMap can't persist
  # them - and erosanix's persistRegistry option can't be combined
  # with enableVulkan (DXVK) upstream. Instead, export the game's two
  # registry keys to .reg files under ~/.local/share/rayman-origins/
  # after each run (winAppPostRun) and import them back before the
  # next (here), so resolution/volume/controls/language survive the
  # ephemeral Wine bottle being torn down. The .reg files are staged
  # through drive_c/windows/temp so `wine reg` only ever sees plain
  # Windows paths. All commands are `|| true`: a persistence failure
  # must never block launching the game.
  winAppPreRun = ''
    REG_DIR="${regDir}"
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$REG_DIR" "$WIN_TEMP"
    for part in user system; do
      if [ -s "$REG_DIR/settings-$part.reg" ]; then
        cp "$REG_DIR/settings-$part.reg" "$WIN_TEMP/rayman-$part.reg"
        $WINE reg import "C:\windows\temp\rayman-$part.reg" >/dev/null 2>&1 || true
      fi
    done
  '';

  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}"
    gamemoderun $WINE "${gameExe}" "$ARGS"
  '';

  winAppPostRun = ''
    REG_DIR="${regDir}"
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$REG_DIR" "$WIN_TEMP"
    if $WINE reg query 'HKCU\Software\Ubisoft\RaymanOrigins' >/dev/null 2>&1; then
      $WINE reg export 'HKCU\Software\Ubisoft\RaymanOrigins' 'C:\windows\temp\rayman-user.reg' /y >/dev/null 2>&1 || true
      if [ -f "$WIN_TEMP/rayman-user.reg" ]; then
        cp "$WIN_TEMP/rayman-user.reg" "$REG_DIR/settings-user.reg"
      fi
    fi
    if $WINE reg query 'HKLM\SOFTWARE\WOW6432Node\Ubisoft\RaymanOrigins' >/dev/null 2>&1; then
      $WINE reg export 'HKLM\SOFTWARE\WOW6432Node\Ubisoft\RaymanOrigins' 'C:\windows\temp\rayman-system.reg' /y >/dev/null 2>&1 || true
      if [ -f "$WIN_TEMP/rayman-system.reg" ]; then
        cp "$WIN_TEMP/rayman-system.reg" "$REG_DIR/settings-system.reg"
      fi
    fi
    wineserver -w >/dev/null 2>&1 || true
  '';

  # DXVK; Wine's built-in wined3d has major rendering issues later in
  # this game (WineHQ bug 30550, via the old d9vk issue tracker),
  # while DXVK is the backend Proton runs it with successfully.
  # Flip to false for wined3d.
  inherit enableVulkan;

  # Wine's default Documents -> $HOME/Documents symlink is replaced
  # with a real directory in the app layer (upstream's mechanism,
  # run before winAppInstall), so ~/Documents stays untouched and
  # saves persist to ~/.local/share/rayman-origins/saves instead.
  # Savegame location per PCGamingWiki:
  # %USERPROFILE%\Documents\My Games\Rayman Origins\Savegame - the
  # "Rayman Origins" dir is mapped whole so the game's temporary
  # SavegameCSavegame_* files land in the same persisted place.
  enabledWineSymlinks = {
    documents = false;
  };

  fileMap = {
    "$HOME/.local/share/rayman-origins/saves" = "drive_c/users/$USER/Documents/My Games/Rayman Origins";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "Rayman Origins (GOG), run through Wine";
    homepage = "https://www.gog.com/game/rayman_origins";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
