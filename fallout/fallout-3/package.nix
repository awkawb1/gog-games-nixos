{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  innoextract,
  xdg-utils,
  gamemode,
  enableVulkan ? true,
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
  #
  # The installer is unpacked with innoextract rather than run under Wine:
  # this GOG Inno Setup 5.5.7 (botva2) wizard aborts in silent mode
  # (/VERYSILENT) before installing anything (same failure class as
  # rayman-origins), and also bundles a 231 MiB .NET 3.5 / dism setup that
  # Fallout 3's patched xlive.dll build does not need. We reproduce the
  # relevant [Run] and goggame-1454315831.script effects manually below:
  # run the bundled MSVC 2005 and DirectX Jun2010 redistributables
  # (non-fatally) and write the Bethesda "Installed Path" registry key
  # FalloutLauncher.exe checks to enable Play.
  winAppInstall = ''
    GAME_DIR="$WINEPREFIX/drive_c/${installDir}"
    GAME_EXE="$GAME_DIR/Fallout3.exe"
    LAUNCHER_EXE="$GAME_DIR/FalloutLauncher.exe"
    DL_DIR=""
    EXTRACT_DIR=""

    cleanup () {
      [ -n "$DL_DIR" ] && rm -rf "$DL_DIR"
      [ -n "$EXTRACT_DIR" ] && rm -rf "$EXTRACT_DIR"
      DL_DIR=""
      EXTRACT_DIR=""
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

      EXTRACT_DIR=$(mktemp -d)
      if ! ${innoextract}/bin/innoextract --progress --gog -d "$EXTRACT_DIR" "$installer"; then
        fail "innoextract failed to unpack $installer."
      fi

      mkdir -p "$(dirname "$GAME_DIR")"
      if [ -d "$GAME_DIR" ]; then
        rm -rf "$GAME_DIR"
      fi
      mv "$EXTRACT_DIR/app" "$GAME_DIR"

      if [ ! -f "$GAME_EXE" ] || [ ! -f "$LAUNCHER_EXE" ]; then
        fail "Extraction ran but Fallout3.exe or FalloutLauncher.exe is missing from $GAME_DIR."
      fi

      # Run the bundled MSVC 2005 and DirectX Jun2010 redistributables
      # non-fatally (Wine ships built-in fallbacks and DXVK handles Direct3D).
      # Skip tmp/dotNetFx35setup.exe and tmp/dotNet357.cmd (not needed by
      # GOG's patched xlive.dll build).
      if [ -f "$EXTRACT_DIR/tmp/MSVC2005/vcredist_x86.exe" ]; then
        if ! $WINE "$EXTRACT_DIR/tmp/MSVC2005/vcredist_x86.exe" /q; then
          echo "Warning: MSVC 2005 redistributable install failed; continuing with Wine's built-in runtime." >&2
        fi
        wineserver -w
      fi
      if [ -f "$EXTRACT_DIR/tmp/directx_Jun2010_redist.exe" ]; then
        if ! $WINE "$EXTRACT_DIR/tmp/directx_Jun2010_redist.exe" /silent; then
          echo "Warning: DirectX Jun2010 redistributable install failed; continuing with Wine's built-in DLLs." >&2
        fi
        wineserver -w
      fi
      cleanup
    fi

    # Reproduce goggame-1454315831.script's Installed Path registry key
    # (written via .reg import to avoid trailing-backslash argv escaping
    # issues; FalloutLauncher.exe checks the 32-bit WOW6432Node view).
    WIN_TEMP="$WINEPREFIX/drive_c/windows/temp"
    mkdir -p "$WIN_TEMP"
    printf '%s\r\n' \
      'Windows Registry Editor Version 5.00' \
      "" \
      '[HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Bethesda Softworks\Fallout3]' \
      '"Installed Path"="C:\\GOG Games\\Fallout 3\\"' \
      "" \
      '[HKEY_LOCAL_MACHINE\SOFTWARE\Bethesda Softworks\Fallout3]' \
      '"Installed Path"="C:\\GOG Games\\Fallout 3\\"' \
      > "$WIN_TEMP/fallout3-install.reg"
    $WINE reg import 'C:\windows\temp\fallout3-install.reg'
    rm -f "$WIN_TEMP/fallout3-install.reg"
    wineserver -w
  '';

  # The launcher creates the game INI files and lets the user choose display
  # settings before starting Fallout3.exe.
  winAppRun = ''
    # Work around the Wine 11.0 mmdevapi/MIDI deadlock on startup: when
    # DirectShow (quartz/devenum) initializes audio for Fallout 3's menu
    # music, mmdevapi loads winealsa.drv as the MIDI driver, finds 0 MIDI
    # devices, and CloseDriver hangs in DRV_FREE waiting on the
    # mmdevapi_midi_n thread (same Wine 11.0 bug as rct3). Disabling
    # winealsa.drv avoids the deadlock while keeping winepulse.drv active
    # for all game audio.
    export WINEDLLOVERRIDES="''${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}winealsa.drv=d"

    cd "$WINEPREFIX/drive_c/${installDir}"
    gamemoderun $WINE FalloutLauncher.exe "$ARGS"
  '';

  inherit enableVulkan;

  # Fallout 3 keeps its configuration and saves under Documents and its
  # plugin/DLC load order (plugins.txt) under AppData/Local (both listed in
  # goggame-1454315831.script). Keep the host's ~/Documents untouched and
  # persist both outside the cached Wine layer.
  enabledWineSymlinks = {
    documents = false;
  };
  fileMap = {
    "$HOME/.local/share/fallout-3/user-data" = "drive_c/users/$USER/Documents/My Games/Fallout3";
    "$HOME/.local/share/fallout-3/local-appdata" = "drive_c/users/$USER/AppData/Local/Fallout3";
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
