{
  lib,
  lgogdownloader,
  libarchive,
  xdg-utils,
  gamemode,
  buildFHSEnv,
  writeShellScript,
  writeShellScriptBin,
  dexArgs ? [ ],
}:
let
  # GOG's product id is 1929434313; gamename is "dex" (confirmed via
  # `lgogdownloader --list=details`). The native Linux installer
  # (`dex_en_6_0_0_0_build_5553_17130.sh`, version `6.0.0.0 Build 5553`,
  # ~2.02 GiB) is a MojoSetup archive whose zip payload unpacks cleanly
  # via `bsdtar` (exit 0).
  gogGame = "dex";

  meta = with lib; {
    description = "Dex (GOG), native Linux build";
    homepage = "https://www.gog.com/game/dex";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };

  # GOG's Linux release is a 32-bit x86 (`i386`, `/lib/ld-linux.so.2`)
  # Unity engine build (`Dex.x86`, plus 64-bit `GamepadConfigTool.x86_64`)
  # linking against `libGL.so.1`, `libX11`, `libXcursor`, `libXrandr`,
  # and `dlopen()`ing PulseAudio/ALSA and `libudev`. (Unity's optional
  # GTK2 `ScreenSelector.so` is omitted because `gtk2` is marked broken
  # in nixpkgs; Unity skips it cleanly and launches straight into the
  # game.) Running inside a `multiArch` `buildFHSEnv` keeps
  # `~/.cache/dex-data` unpatched across Nix store GC while exposing
  # `/lib/ld-linux.so.2` and `/run/opengl-driver-32`.
  runInFhs = buildFHSEnv {
    pname = "dex-fhs";
    version = "6.0.0.0";
    multiArch = true;

    targetPkgs = pkgs: [
      pkgs.gamemode
    ];

    multiPkgs =
      pkgs: with pkgs; [
        libglvnd
        libpulseaudio
        alsa-lib
        alsa-plugins
        systemdLibs
        stdenv.cc.cc.lib
        zlib
        libx11
        libxcursor
        libxext
        libxinerama
        libxi
        libxrandr
        libxscrnsaver
        libxxf86vm
      ];

    runScript = writeShellScript "dex-run" ''
      set -e
      gameDir="$1"
      shift
      cd "$gameDir"
      case "''${1:-}" in
        -t|--config)
          shift
          exec gamemoderun ./GamepadConfigTool.x86_64 "$@"
          ;;
        *)
          exec gamemoderun ./Dex.x86 "$@"
          ;;
      esac
    '';
  };
in
# Native Linux launcher for Dex (no Wine), same pattern as
# day-of-the-tentacle-remastered. The GOG installer isn't fetched during
# `nix build` - by default it's downloaded with lgogdownloader
# (`--platform linux`) on first run (same GOG_LOGIN_METHOD as the other
# games) and extracted into `~/.cache/dex-data`; set DEX_INSTALLER_DIR
# to skip downloading and unpack a `.sh` installer you already have.
writeShellScriptBin "dex" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/dex-data"
  DL_DIR=""
  STAGE_DIR=""

  cleanup () {
    [ -n "$DL_DIR" ] && rm -rf "$DL_DIR"
    [ -n "$STAGE_DIR" ] && rm -rf "$STAGE_DIR"
  }
  trap cleanup EXIT

  fail () {
    echo "$1" >&2
    exit 1
  }

  gameDir=$(find "$DATA_DIR" -type f -name 'Dex.x86' -exec dirname {} \; 2>/dev/null | head -n1)

  if [ -z "$gameDir" ] || [ ! -d "$gameDir/Dex_Data" ]; then
    if [ -n "''${DEX_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $DEX_INSTALLER_DIR"
      installer=$(find "$DEX_INSTALLER_DIR" -iname '*dex*.sh' ! -iname 'patch_*' | head -n1)
      if [ -z "$installer" ]; then
        fail "DEX_INSTALLER_DIR=$DEX_INSTALLER_DIR has no Dex Linux .sh installer in it."
      fi
    else
      if ! ${lgogdownloader}/bin/lgogdownloader --check-login-status >/dev/null 2>&1; then
        case "''${GOG_LOGIN_METHOD:-cli}" in
          browser|gui)
            echo "Not logged in to GOG - opening browser login"
            PATH="${lib.makeBinPath [ xdg-utils ]}:$PATH" ${lgogdownloader}/bin/lgogdownloader --browser-login
            ;;
          *)
            echo "Not logged in to GOG - running CLI login"
            ${lgogdownloader}/bin/lgogdownloader --login
            ;;
        esac
      fi

      DL_DIR=$(mktemp -d)

      # `--platform linux` pulls only the single Linux MojoSetup `.sh`
      # installer (lgogdownloader defaults to w+l); `basegame_installers`
      # excludes extras and obsolete older patches.
      ok=0
      for attempt in 1 2 3; do
        if ${lgogdownloader}/bin/lgogdownloader --download --game "^${gogGame}$" --platform linux --include basegame_installers --directory "$DL_DIR"; then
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
      installer=$(find "$DL_DIR" -iname '*dex*.sh' ! -iname 'patch_*' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded GOG Linux installer in $DL_DIR"
      fi
    fi

    # Extract into a sibling staging dir and move into place atomically
    # so an interrupted extraction never leaves a half-unpacked cache
    # directory behind.
    STAGE_DIR="$DATA_DIR.incomplete.$$"
    rm -rf "$STAGE_DIR"
    mkdir -p "$STAGE_DIR"
    echo "Extracting $installer..."
    if ! ${libarchive}/bin/bsdtar --strip-components=2 -xf "$installer" -C "$STAGE_DIR" data/noarch; then
      fail "bsdtar failed to unpack $installer."
    fi

    gameDir=$(find "$STAGE_DIR" -type f -name 'Dex.x86' -exec dirname {} \; 2>/dev/null | head -n1)
    if [ -z "$gameDir" ] || [ ! -d "$gameDir/Dex_Data" ]; then
      fail "Extracted installer but could not find Dex.x86 and Dex_Data under $STAGE_DIR."
    fi
    chmod +x "$gameDir/Dex.x86"
    [ -f "$gameDir/GamepadConfigTool.x86_64" ] && chmod +x "$gameDir/GamepadConfigTool.x86_64"

    rm -rf "$DATA_DIR"
    mv "$STAGE_DIR" "$DATA_DIR"
    STAGE_DIR=""
    gameDir=$(find "$DATA_DIR" -type f -name 'Dex.x86' -exec dirname {} \; 2>/dev/null | head -n1)

    # Explicitly remove the downloaded archive before `exec` replaces
    # the shell (EXIT traps do not run across `exec`).
    if [ -n "$DL_DIR" ]; then
      rm -rf "$DL_DIR"
      DL_DIR=""
    fi
  fi

  exec ${runInFhs}/bin/dex-fhs "$gameDir" \
    ${lib.escapeShellArgs dexArgs} \
    "$@"
''
// {
  inherit meta;
}
