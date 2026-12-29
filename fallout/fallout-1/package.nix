{
  lib,
  lgogdownloader,
  innoextract,
  xdg-utils,
  falloutCE,
  python3,
  wayland-utils,
  xrandr,
  symlinkJoin,
  writeShellScript,
  writeShellScriptBin,
}:
let
  # This is the legacy standalone GOG Fallout product. Anchor the slug so
  # lgogdownloader cannot select the newer Fallout package product.
  gogGame = "fallout_game";

  meta = with lib; {
    description = "Fallout (GOG) using Fallout Community Edition";
    homepage = "https://github.com/alexbatalov/fallout1-ce";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };

  detectDisplayResolution = writeShellScript "detect-display-resolution" ''
    exec ${python3}/bin/python3 - <<'PYEOF'
    import os
    import re
    import subprocess


    def valid(w, h):
        return w >= 640 and h >= 480


    def detect():
        if os.environ.get("WAYLAND_DISPLAY"):
            try:
                out = subprocess.check_output(
                    ["${wayland-utils}/bin/wayland-info", "-i", "wl_output"],
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=5,
                )
                transform = "normal"
                mode_res = None
                for line in out.splitlines():
                    if line.startswith("interface:"):
                        transform = "normal"
                        mode_res = None
                    elif m := re.search(r"output_transform:\s*([^,\s]+)", line):
                        transform = m.group(1)
                    elif m := re.search(
                        r"width:\s*(\d+)\s*px,\s*height:\s*(\d+)\s*px", line
                    ):
                        mode_res = (int(m.group(1)), int(m.group(2)))
                    elif mode_res and (m := re.search(r"flags:\s*(.*)", line)):
                        if re.search(r"\bcurrent\b", m.group(1)):
                            w, h = mode_res
                            if transform in ("90", "270", "flipped-90", "flipped-270"):
                                w, h = h, w
                            if valid(w, h):
                                return (w, h)
                        mode_res = None
            except Exception:
                pass

        if os.environ.get("DISPLAY"):
            try:
                out = subprocess.check_output(
                    ["${xrandr}/bin/xrandr", "--current"],
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=5,
                )
                fallback = None
                screen_res = None
                for line in out.splitlines():
                    if m := re.match(
                        r"^\S+\s+connected\s+(primary\s+)?(\d+)x(\d+)\+\d+\+\d+",
                        line,
                    ):
                        res = (int(m.group(2)), int(m.group(3)))
                        if valid(*res):
                            if m.group(1):
                                return res
                            if fallback is None:
                                fallback = res
                    elif screen_res is None and (
                        m := re.search(r"\bcurrent\s+(\d+)\s*x\s*(\d+)\b", line)
                    ):
                        res = (int(m.group(1)), int(m.group(2)))
                        if valid(*res):
                            screen_res = res
                if fallback:
                    return fallback
                if screen_res:
                    return screen_res
            except Exception:
                pass

        return (1280, 720)


    w, h = detect()
    print(w, h)
    PYEOF
  '';

  launcher = writeShellScriptBin "fallout" ''
  set -e

  # Match Fallout CE's launcher, which looks for game assets here.
  DATA_DIR="''${XDG_DATA_HOME:-$HOME/.local/share}/fallout-ce"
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

  hasGameData () {
    root="$1"
    { [ -f "$root/MASTER.DAT" ] || [ -f "$root/master.dat" ]; } || return 1
    { [ -f "$root/CRITTER.DAT" ] || [ -f "$root/critter.dat" ]; } || return 1
    [ -d "$root/DATA" ] || [ -d "$root/data" ]
  }

  if ! hasGameData "$DATA_DIR"; then
    if [ -n "''${FALLOUT_INSTALLER_DIR:-}" ]; then
      echo "Using local Windows installer files from $FALLOUT_INSTALLER_DIR"
      installer=$(find "$FALLOUT_INSTALLER_DIR" -iname 'setup_fallout_1.2_*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "FALLOUT_INSTALLER_DIR=$FALLOUT_INSTALLER_DIR has no setup_fallout_1.2_*.exe in it."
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

      # basegame_installers fetches the English setup executable and its
      # companion -1.bin; --platform windows excludes other platforms.
      ok=0
      for attempt in 1 2 3; do
        if ${lgogdownloader}/bin/lgogdownloader --download --game "^${gogGame}$" --platform windows --include basegame_installers --directory "$DL_DIR"; then
          ok=1
          break
        fi
        echo "lgogdownloader --download failed (attempt $attempt/3), retrying in 5s..." >&2
        sleep 5
      done

      if [ "$ok" -ne 1 ]; then
        fail "Failed to download the Fallout GOG installer after 3 attempts."
      fi

      installer=$(find "$DL_DIR" -iname 'setup_fallout_1.2_*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded Fallout installer in $DL_DIR"
      fi
    fi

    mkdir -p "$(dirname "$DATA_DIR")"
    STAGE_DIR=$(mktemp -d "''${DATA_DIR}.incomplete.XXXXXX")
    echo "Extracting Fallout game data from $installer..."
    if ! ${innoextract}/bin/innoextract --gog --exclude-temp --output-dir "$STAGE_DIR" "$installer"; then
      fail "innoextract failed to unpack $installer."
    fi
    if ! hasGameData "$STAGE_DIR"; then
      fail "Extracted Fallout installer but could not find MASTER.DAT, CRITTER.DAT, and DATA/ under $STAGE_DIR."
    fi

    # Reuse an empty directory if Fallout CE created one earlier. Otherwise
    # stage a fresh install atomically; merge into a nonempty data dir without
    # replacing any existing config or saves.
    if [ -d "$DATA_DIR" ] && [ -z "$(find "$DATA_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]; then
      rmdir "$DATA_DIR"
    fi
    if [ ! -e "$DATA_DIR" ] && [ ! -L "$DATA_DIR" ]; then
      mv "$STAGE_DIR" "$DATA_DIR"
      STAGE_DIR=""
    else
      mkdir -p "$DATA_DIR"
      cp -a -n "$STAGE_DIR/." "$DATA_DIR/"
    fi
    if ! hasGameData "$DATA_DIR"; then
      fail "Fallout game data is incomplete under $DATA_DIR."
    fi
  fi

  # GOG ships uppercase asset names; Fallout CE on Linux needs the config
  # paths to match that case. Existing user configs are left untouched.
  if [ ! -e "$DATA_DIR/fallout.cfg" ] && [ ! -L "$DATA_DIR/fallout.cfg" ]; then
    if [ -f "$DATA_DIR/MASTER.DAT" ]; then
      masterDat="MASTER.DAT"
    else
      masterDat="master.dat"
    fi
    if [ -f "$DATA_DIR/CRITTER.DAT" ]; then
      critterDat="CRITTER.DAT"
    else
      critterDat="critter.dat"
    fi
    if [ -d "$DATA_DIR/DATA" ]; then
      dataFolder="DATA"
    else
      dataFolder="data"
    fi
    if [ -d "$DATA_DIR/$dataFolder/SOUND/MUSIC" ]; then
      musicPath="$dataFolder/SOUND/MUSIC/"
    else
      musicPath="$dataFolder/sound/music/"
    fi
    saveDir="$DATA_DIR/savegame"
    mkdir -p "$saveDir"
    if ! (
      set -o noclobber
      cat > "$DATA_DIR/fallout.cfg" <<FALLOUT_CONFIG
[system]
master_dat=$masterDat
master_patches=$dataFolder
critter_dat=$critterDat
critter_patches=$dataFolder
language=english
free_space=0
save_path=$saveDir

[sound]
music_path1=$musicPath
music_path2=$musicPath
FALLOUT_CONFIG
    ); then
      if [ ! -e "$DATA_DIR/fallout.cfg" ]; then
        echo "Could not create $DATA_DIR/fallout.cfg; Fallout CE will use its defaults." >&2
      fi
    fi
  fi

  # Fallout CE supports modern resolutions through f1_res.ini. Default to
  # fullscreen at the detected display resolution (falling back to 1280x720);
  # preserve any display settings the user already has.
  if [ ! -e "$DATA_DIR/f1_res.ini" ] && [ ! -L "$DATA_DIR/f1_res.ini" ]; then
    scrWidth=1280
    scrHeight=720
    if detectedRes=$(${detectDisplayResolution} 2>/dev/null) && read -r detW detH <<< "$detectedRes"; then
      case "$detW:$detH" in
        *[!0-9:]*) ;;
        [0-9]*:[0-9]*)
          scrWidth="$detW"
          scrHeight="$detH"
          ;;
      esac
    fi
    if ! (
      set -o noclobber
      cat > "$DATA_DIR/f1_res.ini" <<FALLOUT_RES
[MAIN]
SCR_WIDTH=$scrWidth
SCR_HEIGHT=$scrHeight
WINDOWED=0
FALLOUT_RES
    ); then
      if [ ! -e "$DATA_DIR/f1_res.ini" ]; then
        echo "Could not create $DATA_DIR/f1_res.ini; Fallout CE will use its defaults." >&2
      fi
    fi
  fi

  # EXIT traps do not run across exec, so remove temporary installer data.
  if [ -n "$DL_DIR" ]; then
    rm -rf "$DL_DIR"
    DL_DIR=""
  fi
  if [ -n "$STAGE_DIR" ]; then
    rm -rf "$STAGE_DIR"
    STAGE_DIR=""
  fi

  exec ${falloutCE}/bin/fallout-ce "$@"
'';

  settings = writeShellScriptBin "set-fallout-settings" ''
    exec ${python3}/bin/python3 ${../set-fallout-settings.py} --game fallout "$@"
  '';
in
symlinkJoin {
  name = "fallout";
  paths = [
    launcher
    settings
  ];
  inherit meta;
}
