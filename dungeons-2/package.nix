{
  lib,
  lgogdownloader,
  libarchive,
  xdg-utils,
  gamemode,
  buildFHSEnv,
  writeShellScript,
  writeShellScriptBin,
}:
let
  gogGame = "dungeons_2";
  version = "1.6.1";

  meta = with lib; {
    description = "Dungeons 2 (GOG), native Linux build";
    homepage = "https://www.gog.com/game/dungeons_2";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };

  runtimePkgs =
    pkgs: with pkgs; [
      SDL2
      libglvnd
      libx11
      libxau
      libxcb
      libxcursor
      libxdmcp
      libxext
      libxfixes
      libxinerama
      libxi
      libxrandr
      libxrender
      libxscrnsaver
      libxxf86vm
      alsa-lib
      alsa-plugins
      libpulseaudio
      systemdLibs
      stdenv.cc.cc.lib
      zlib
    ];

  runInFhs = buildFHSEnv {
    pname = "dungeons-2-fhs";
    inherit version;
    multiArch = true;

    targetPkgs =
      pkgs:
      [
        pkgs.bash
        pkgs.coreutils
        pkgs.findutils
        pkgs.util-linux
        pkgs.gamemode
      ]
      ++ (runtimePkgs pkgs);

    multiPkgs = runtimePkgs;

    runScript = writeShellScript "dungeons-2-fhs-run" ''
      set -e
      gameDir="$1"
      shift
      cd "$gameDir"
      case "''${1:-}" in
        -h|--help|-v|--version|-p|--sysrep)
          exec ./start.sh "$@"
          ;;
        *)
          exec gamemoderun ./start.sh "$@"
          ;;
      esac
    '';
  };
in
writeShellScriptBin "dungeons-2" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/dungeons-2-data"
  DL_DIR=""
  STAGE_DIR=""

  cleanup () {
    [ -n "$DL_DIR" ] && rm -rf "$DL_DIR"
    [ -n "$STAGE_DIR" ] && rm -rf "$STAGE_DIR"
    return 0
  }
  trap cleanup EXIT

  fail () {
    echo "$1" >&2
    exit 1
  }

  findGameExe () {
    find "$1" -type f \( -iname 'Dungeons2.x86_64' -o -iname 'Dungeons2.x86' \) -print -quit 2>/dev/null || true
  }

  gameExe=$(findGameExe "$DATA_DIR")
  if [ ! -f "$DATA_DIR/start.sh" ] || [ -z "$gameExe" ]; then
    if [ -n "''${DUNGEONS_2_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $DUNGEONS_2_INSTALLER_DIR"
      installer=$(find "$DUNGEONS_2_INSTALLER_DIR" -iname 'gog_dungeons_2_*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "DUNGEONS_2_INSTALLER_DIR=$DUNGEONS_2_INSTALLER_DIR has no gog_dungeons_2_*.sh installer in it."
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

      # Use only GOG's Linux installer; the product also has Windows
      # and macOS downloads.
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
        fail "Failed to download the GOG Linux installer after 3 attempts."
      fi

      # No -maxdepth: lgogdownloader nests files under a
      # $DL_DIR/<gamename>/ subdirectory.
      installer=$(find "$DL_DIR" -iname 'gog_dungeons_2_*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded Dungeons 2 Linux installer in $DL_DIR"
      fi
    fi

    # Extract the Linux game into a staging directory and only replace the
    # cache after confirming that its launcher and Unity binary are present.
    STAGE_DIR="$DATA_DIR.incomplete.$$"
    rm -rf "$STAGE_DIR"
    mkdir -p "$STAGE_DIR"
    echo "Extracting $installer..."
    if ! ${libarchive}/bin/bsdtar --strip-components=2 -xf "$installer" -C "$STAGE_DIR" data/noarch; then
      fail "bsdtar failed to unpack $installer."
    fi

    gameExe=$(findGameExe "$STAGE_DIR")
    if [ ! -f "$STAGE_DIR/start.sh" ] || [ -z "$gameExe" ]; then
      fail "Extracted installer but could not find start.sh and a Dungeons2 Linux binary under $STAGE_DIR."
    fi
    chmod +x "$STAGE_DIR/start.sh" "$gameExe"

    rm -rf "$DATA_DIR"
    mv "$STAGE_DIR" "$DATA_DIR"
    STAGE_DIR=""
  fi

  gameExe=$(findGameExe "$DATA_DIR")
  if [ -z "$gameExe" ]; then
    fail "Could not locate the Dungeons 2 Linux binary under $DATA_DIR."
  fi
  gameDir=$(dirname "$gameExe")

  # GOG/PCGamingWiki place Linux saves in a savegames directory. Link
  # both likely GOG layouts to one persistent XDG data directory.
  saveDir="''${XDG_DATA_HOME:-$HOME/.local/share}/dungeons-2/savegames"
  mkdir -p "$saveDir"
  link_save_dir () {
    local gameSaveDir="$1"
    if [ -d "$gameSaveDir" ] && [ ! -L "$gameSaveDir" ]; then
      cp -an "$gameSaveDir/." "$saveDir/"
      rm -rf "$gameSaveDir"
    fi
    mkdir -p "$(dirname "$gameSaveDir")"
    if [ ! -L "$gameSaveDir" ]; then
      rm -rf "$gameSaveDir"
      ln -s "$saveDir" "$gameSaveDir"
    fi
  }
  link_save_dir "$DATA_DIR/savegames"
  link_save_dir "$gameDir/savegames"

  # EXIT traps do not run across `exec`, so remove the download temp first.
  if [ -n "$DL_DIR" ]; then
    rm -rf "$DL_DIR"
    DL_DIR=""
  fi

  exec ${runInFhs}/bin/dungeons-2-fhs "$DATA_DIR" "$@"
''
// {
  inherit meta;
}
