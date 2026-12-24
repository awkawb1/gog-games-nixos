{
  lib,
  lgogdownloader,
  libarchive,
  xdg-utils,
  gamemode,
  dosbox,
  writeShellScriptBin,
}:
let
  # GOG's product id is 1207658927 and slug is "dragonsphere", confirmed
  # via `lgogdownloader --list=details`. Its English Linux installer is
  # gog_dragonsphere_2.0.0.3.sh (~79 MiB).
  gogGame = "dragonsphere";
  version = "2.0.0.3";

  meta = with lib; {
    description = "Dragonsphere (GOG), DOSBox data with nixpkgs DOSBox";
    homepage = "https://www.gog.com/game/dragonsphere";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
in
writeShellScriptBin "dragonsphere" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/dragonsphere-data"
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

  case "''${1:-}" in
    -h|--help)
      cat <<'HELP'
Usage: dragonsphere [DOSBox options]

Launches the GOG Dragonsphere game data with nixpkgs DOSBox.
Pass --version to show the GOG data version.
HELP
      exit 0
      ;;
    -v|--version)
      echo "Dragonsphere ${version} (GOG)"
      exit 0
      ;;
    -s|--start)
      shift
      ;;
  esac

  if [ ! -f "$DATA_DIR/data/GAME.GOG" ] || \
     [ ! -f "$DATA_DIR/dosboxDragonsphere.conf" ] || \
     [ ! -f "$DATA_DIR/dosboxDragonsphere_single.conf" ]; then
    if [ -n "''${DRAGONSPHERE_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $DRAGONSPHERE_INSTALLER_DIR"
      installer=$(find "$DRAGONSPHERE_INSTALLER_DIR" -iname 'gog_dragonsphere_*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "DRAGONSPHERE_INSTALLER_DIR=$DRAGONSPHERE_INSTALLER_DIR has no gog_dragonsphere_*.sh installer in it."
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
      installer=$(find "$DL_DIR" -iname 'gog_dragonsphere_*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded Dragonsphere Linux installer in $DL_DIR"
      fi
    fi

    # Extract the game data and GOG's DOSBox configs, but use the
    # nixpkgs DOSBox binary rather than GOG's bundled executable.
    STAGE_DIR="$DATA_DIR.incomplete.$$"
    rm -rf "$STAGE_DIR"
    mkdir -p "$STAGE_DIR"
    echo "Extracting $installer..."
    if ! ${libarchive}/bin/bsdtar \
      --strip-components=2 \
      -xf "$installer" \
      -C "$STAGE_DIR" \
      data/noarch/data \
      data/noarch/dosboxDragonsphere.conf \
      data/noarch/dosboxDragonsphere_single.conf
    then
      fail "bsdtar failed to unpack $installer."
    fi

    if [ ! -f "$STAGE_DIR/data/GAME.GOG" ] || \
       [ ! -f "$STAGE_DIR/data/GAME.INS" ] || \
       [ ! -f "$STAGE_DIR/data/DRAGON/SPHERE.EXE" ] || \
       [ ! -f "$STAGE_DIR/dosboxDragonsphere.conf" ] || \
       [ ! -f "$STAGE_DIR/dosboxDragonsphere_single.conf" ]; then
      fail "Extracted installer but could not find Dragonsphere game data and DOSBox configs under $STAGE_DIR."
    fi

    rm -rf "$DATA_DIR"
    mv "$STAGE_DIR" "$DATA_DIR"
    STAGE_DIR=""
  fi

  gameData="$DATA_DIR/data/DRAGON"
  saveDir="''${XDG_DATA_HOME:-$HOME/.local/share}/dragonsphere/saves"
  configDir="''${XDG_CONFIG_HOME:-$HOME/.config}/dragonsphere"
  mkdir -p "$saveDir" "$configDir"

  # DOSBox mounts data/ as C: and runs from C:\DRAGON, where the game
  # stores CONFIG.DRA and its DRAGxxx.SAV/SAVES.DIR files. Link those
  # mutable files outside the extracted cache so they survive re-extracts.
  persist_file () {
    local gameFile="$1"
    local hostFile="$2"

    if [ -f "$gameFile" ] && [ ! -L "$gameFile" ]; then
      if [ ! -e "$hostFile" ] || [ "$gameFile" -nt "$hostFile" ]; then
        mv "$gameFile" "$hostFile"
      else
        rm -f "$gameFile"
      fi
    fi
    if [ ! -L "$gameFile" ]; then
      rm -f "$gameFile"
      ln -s "$hostFile" "$gameFile"
    fi
  }

  persist_file "$gameData/CONFIG.DRA" "$configDir/CONFIG.DRA"
  persist_file "$DATA_DIR/mapper.txt" "$configDir/mapper.txt"
  persist_file "$gameData/SAVES.DIR" "$saveDir/SAVES.DIR"
  for slot in {000..099}; do
    persist_file "$gameData/DRAG$slot.SAV" "$saveDir/DRAG$slot.SAV"
  done

  # EXIT traps do not run across `exec`, so delete the temporary download
  # before starting the game.
  if [ -n "$DL_DIR" ]; then
    rm -rf "$DL_DIR"
    DL_DIR=""
  fi

  cd "$DATA_DIR"
  exec ${gamemode}/bin/gamemoderun ${dosbox}/bin/dosbox \
    -conf "$DATA_DIR/dosboxDragonsphere.conf" \
    -conf "$DATA_DIR/dosboxDragonsphere_single.conf" \
    -noconsole \
    "$@" \
    -c exit
''
// {
  inherit meta;
}
