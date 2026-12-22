{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  xrandr,
  gamemode,
  cliInstall ? true,
  enableVulkan ? true,
  graphicsDriver ? "auto",
}:
let
  # GOG's base product slug is "deus_ex" (product id 1207658995); the
  # official "Deus Ex Revision Mod" is attached as a free GOG DLC
  # (`deus_ex_revision_mod`, product id 1525634891, ~3.29 GiB across
  # `.exe` + `-1.bin`), confirmed via `lgogdownloader --list=details`
  # and `innoextract --gog-game-id`. Installing Revision requires the
  # base GOTY install first so Revision can layer into `Revision/` and
  # reference `..\..\{Maps,Textures,Sounds,Music,System}`.
  gogGame = "deus_ex";
  # Primary playTask in `goggame-1525634891.info`:
  # path "Revision//system//Revision.exe", workingDir "Revision//system".
  installDir = "GOG Games/Deus Ex GOTY";
  revisionDir = "${installDir}/Revision";
  gameExe = "Revision.exe";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "deus-ex-revision";
  version = "1.6.3.0";

  wine = wineWow64Packages.stable;
  wineArch = "win64";

  dontUnpack = true;
  buildInputs = [
    lgogdownloader
    xdg-utils
    xrandr
    gamemode
  ];

  # Runs the first time the launcher is executed (not during `nix build`),
  # so it has network access and isn't constrained by the build sandbox.
  #
  # Login method is chosen with GOG_LOGIN_METHOD=cli|browser (default: cli):
  #   cli     - lgogdownloader's interactive terminal login (may hit a CAPTCHA)
  #   browser - opens your system browser via xdg-open; dodges CAPTCHAs
  #
  # To use installer files you already have instead of fetching them again,
  # set DEUS_EX_REVISION_INSTALLER_DIR to a directory containing
  # setup_deus_ex_revision*.exe (plus its -1.bin) and setup_deus_ex_goty*.exe
  # (or keep setup_deus_ex_goty*.exe in DEUS_EX_INSTALLER_DIR); lgogdownloader
  # is skipped entirely in that case.
  #
  # cliInstall (default true) runs both Inno Setup installers silently with
  # /SP- /SUPPRESSMSGBOXES /VERYSILENT (both verified rc=0 in a scratch
  # prefix; the Revision installer auto-detects the GOTY install dir from
  # GOG's registry key written by the base installer).
  winAppInstall = ''
    GAME_EXE="$WINEPREFIX/drive_c/${revisionDir}/System/${gameExe}"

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
      gotyInstaller=""
      revInstaller=""

      if [ -n "''${DEUS_EX_REVISION_INSTALLER_DIR:-}" ]; then
        echo "Using local Revision installer files from $DEUS_EX_REVISION_INSTALLER_DIR"
        revInstaller=$(find "$DEUS_EX_REVISION_INSTALLER_DIR" -iname 'setup_deus_ex_revision*.exe' | head -n1)
        if [ -z "$revInstaller" ]; then
          fail "DEUS_EX_REVISION_INSTALLER_DIR=$DEUS_EX_REVISION_INSTALLER_DIR has no setup_deus_ex_revision*.exe in it."
        fi
        gotyInstaller=$(find "$DEUS_EX_REVISION_INSTALLER_DIR" -iname 'setup_deus_ex_goty*.exe' | head -n1)
        if [ -z "$gotyInstaller" ] && [ -n "''${DEUS_EX_INSTALLER_DIR:-}" ]; then
          echo "Using local base GOTY installer files from $DEUS_EX_INSTALLER_DIR"
          gotyInstaller=$(find "$DEUS_EX_INSTALLER_DIR" -iname 'setup_deus_ex_goty*.exe' | head -n1)
        fi
        if [ -z "$gotyInstaller" ]; then
          fail "Could not find setup_deus_ex_goty*.exe in DEUS_EX_REVISION_INSTALLER_DIR or DEUS_EX_INSTALLER_DIR."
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

        # Anchored "^deus_ex$". Pulls both the base GOTY installer and
        # the official Revision DLC installer (`.exe` + `-1.bin`),
        # excluding soundtrack/manual/achievement extras.
        ok=0
        for attempt in 1 2 3; do
          if lgogdownloader --download --game "^${gogGame}$" --include basegame_installers,dlc_installers --directory "$DL_DIR"; then
            ok=1
            break
          fi
          echo "lgogdownloader --download failed (attempt $attempt/3), retrying in 5s..." >&2
          sleep 5
        done

        if [ "$ok" -ne 1 ]; then
          fail "Failed to download the GOG installers after 3 attempts."
        fi

        # No -maxdepth: lgogdownloader nests base files under
        # $DL_DIR/deus_ex/ and DLC files under $DL_DIR/deus_ex/dlc/...
        gotyInstaller=$(find "$DL_DIR" -iname 'setup_deus_ex_goty*.exe' | head -n1)
        revInstaller=$(find "$DL_DIR" -iname 'setup_deus_ex_revision*.exe' | head -n1)
        if [ -z "$gotyInstaller" ]; then
          fail "Could not find the downloaded base GOTY installer in $DL_DIR"
        fi
        if [ -z "$revInstaller" ]; then
          fail "Could not find the downloaded Revision DLC installer in $DL_DIR (make sure the free Deus Ex Revision Mod DLC is claimed on your GOG account)"
        fi
      fi

      echo "Installing Deus Ex GOTY base game..."
      ${
        if cliInstall then
          ''$WINE "$gotyInstaller" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$gotyInstaller" /SP-''
      }
      wineserver -w

      echo "Installing Deus Ex Revision DLC..."
      ${
        if cliInstall then
          ''$WINE "$revInstaller" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$revInstaller" /SP-''
      }
      wineserver -w

      if [ ! -f "$GAME_EXE" ]; then
        fail "Install ran but $GAME_EXE is missing."
      fi

      # The Revision installer ships RevisionDefault.ini and
      # RevisionDefUser.ini rather than pre-creating Revision.ini /
      # RevisionUser.ini. Pre-seed them here so erosanix's fileMap
      # doesn't create empty 0-byte .ini files (Unreal Engine 1 treats
      # an empty .ini as already existing and aborts instead of copying
      # the defaults).
      #
      # Also switch AudioDevice from RGalaxy.GalaxyAudioSubsystem to
      # Revision's bundled OpenAL driver (ALAudio.ALAudioSubsystem) and
      # set FirstRun=1100: under Wine 11.0, RGalaxy.dll deadlocks on
      # launch (RtlpWaitForCriticalSection at 0x1067b670 inside
      # RGalaxy.dll's 0x10600000+0xa1000 image), and skipping the
      # first-run wizard preserves D3D9Drv.D3D9RenderDevice (DXVK) and
      # ALAudio out of the box.
      REV_SYS="$WINEPREFIX/drive_c/${revisionDir}/System"
      if [ ! -f "$REV_SYS/Revision.ini" ]; then
        cp "$REV_SYS/RevisionDefault.ini" "$REV_SYS/Revision.ini"
        sed -i \
          -e 's/^FirstRun=0\r\?$/FirstRun=1100\r/' \
          -e 's/^AudioDevice=RGalaxy\.GalaxyAudioSubsystem\r\?$/AudioDevice=ALAudio.ALAudioSubsystem\r/' \
          "$REV_SYS/Revision.ini"
      fi
      [ -f "$REV_SYS/RevisionUser.ini" ] || cp "$REV_SYS/RevisionDefUser.ini" "$REV_SYS/RevisionUser.ini"
    fi
  '';

  # Launches Revision/System/Revision.exe with workingDir Revision/System/
  # (matching goggame-1525634891.info). Extra arguments pass through "$ARGS".
  #
  # RevisionDefault.ini defaults to 1024x768 in both [WinDrv.WindowsClient]
  # and [WinDrvLite.WindowsClientLite], which renders in a corner of a
  # single-mode Wayland/XWayland desktop instead of filling it. While
  # Revision.ini still holds that 1024x768 default, bump it to the
  # xrandr-detected display mode (D3D9Drv supports native widescreen
  # resolutions like 1920x1080); any resolution chosen in-game later is
  # left alone. `--follow-symlinks` preserves erosanix's fileMap symlink.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${revisionDir}/System"
    if [ -f Revision.ini ] && grep -q '^FullscreenViewportX=1024[[:cntrl:]]*$' Revision.ini && grep -q '^FullscreenViewportY=768[[:cntrl:]]*$' Revision.ini; then
      read -r det_w det_h <<EOF
$(xrandr --current 2>/dev/null | sed -n 's/.*current \([0-9]*\) x \([0-9]*\).*/\1 \2/p' | head -n1)
EOF
      if [ -n "$det_w" ] && [ -n "$det_h" ] && [ "$det_w" != "1024" ]; then
        echo "Setting Revision resolution to ''${det_w}x''${det_h} (detected display mode; was 1024x768 default)"
        sed -i --follow-symlinks \
          -e "s/^FullscreenViewportX=1024\r\?$/FullscreenViewportX=$det_w\r/" \
          -e "s/^FullscreenViewportY=768\r\?$/FullscreenViewportY=$det_h\r/" \
          Revision.ini || true
      fi
    fi
    gamemoderun $WINE ${gameExe} "$ARGS"
  '';

  # Revision defaults to D3D9Drv.D3D9RenderDevice (Direct3D 9), which
  # DXVK translates cleanly to Vulkan.
  inherit enableVulkan graphicsDriver;

  # Saves live in Revision\Save\ (`SavePath=..\Save`), with alternate
  # gameplay modes (Biomod, Shifter, Human Revolution, Vanilla) writing
  # to sibling *Save directories under Revision\. Config files are
  # Revision\System\Revision.ini and RevisionUser.ini (seeded in
  # winAppInstall above).
  fileMap = {
    "$HOME/.local/share/deus-ex-revision/save" = "drive_c/${revisionDir}/Save";
    "$HOME/.local/share/deus-ex-revision/biomod-save" = "drive_c/${revisionDir}/BiomodSave";
    "$HOME/.local/share/deus-ex-revision/shifter-save" = "drive_c/${revisionDir}/ShifterSave";
    "$HOME/.local/share/deus-ex-revision/hr-save" = "drive_c/${revisionDir}/HRSave";
    "$HOME/.local/share/deus-ex-revision/vanilla-save" = "drive_c/${revisionDir}/VanillaSave";
    "$HOME/.local/share/deus-ex-revision/config/Revision.ini" = "drive_c/${revisionDir}/System/Revision.ini";
    "$HOME/.local/share/deus-ex-revision/config/RevisionUser.ini" = "drive_c/${revisionDir}/System/RevisionUser.ini";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    runHook postInstall
  '';

  meta = with lib; {
    description = "Deus Ex: Revision (GOG), run through Wine";
    homepage = "https://www.gog.com/game/deus_ex_revision";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
