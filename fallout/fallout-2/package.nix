{
  lib,
  lgogdownloader,
  innoextract,
  xdg-utils,
  fallout2CE,
  python3,
  wayland-utils,
  xrandr,
  symlinkJoin,
  writeShellScript,
  writeShellScriptBin,
}:
let
  # GOG product ID 1440151285, slug "fallout_2_game" (confirmed via
  # `lgogdownloader --list=details` and `innoextract --gog-game-id`).
  # Anchor the slug so lgogdownloader only matches Fallout 2.
  gogGame = "fallout_2_game";

  meta = with lib; {
    description = "Fallout 2 (GOG) using Fallout 2 Community Edition";
    homepage = "https://github.com/alexbatalov/fallout2-ce";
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

  launcher = writeShellScriptBin "fallout-2" ''
  set -e

  # Match nixpkgs fallout2-ce's launcher, which looks for game assets here.
  DATA_DIR="''${XDG_DATA_HOME:-$HOME/.local/share}/fallout2-ce"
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
    [ -f "$root/master.dat" ] || return 1
    [ -f "$root/critter.dat" ] || return 1
    [ -d "$root/data" ] || return 1
    [ -d "$root/sound/music" ] || [ -d "$root/data/sound/music" ]
  }

  if ! hasGameData "$DATA_DIR"; then
    if [ -n "''${FALLOUT_2_INSTALLER_DIR:-}" ]; then
      echo "Using local Windows installer files from $FALLOUT_2_INSTALLER_DIR"
      installer=$(find "$FALLOUT_2_INSTALLER_DIR" -iname 'setup_fallout_2*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "FALLOUT_2_INSTALLER_DIR=$FALLOUT_2_INSTALLER_DIR has no setup_fallout_2*.exe in it."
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
        fail "Failed to download the Fallout 2 GOG installer after 3 attempts."
      fi

      # No -maxdepth: lgogdownloader nests files under $DL_DIR/<gamename>/.
      installer=$(find "$DL_DIR" -iname 'setup_fallout_2*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded Fallout 2 installer in $DL_DIR"
      fi
    fi

    mkdir -p "$(dirname "$DATA_DIR")"
    STAGE_DIR=$(mktemp -d "''${DATA_DIR}.incomplete.XXXXXX")
    echo "Extracting Fallout 2 game data from $installer..."
    if ! ${innoextract}/bin/innoextract --gog --exclude-temp --output-dir "$STAGE_DIR" "$installer"; then
      fail "innoextract failed to unpack $installer."
    fi

    # Drop bundled Windows DirectX / .NET redistributables (~100+ MiB) that
    # the native Fallout 2 Community Edition engine never uses.
    rm -rf "$STAGE_DIR/__redist"

    if ! hasGameData "$STAGE_DIR"; then
      fail "Extracted Fallout 2 installer but could not find master.dat, critter.dat, data/, and sound/music/ under $STAGE_DIR."
    fi

    # Reuse an empty directory if fallout2-ce created one earlier. Otherwise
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
      fail "Fallout 2 game data is incomplete under $DATA_DIR."
    fi
  fi

  # Seed a minimal fallout2.cfg matching GOG's extracted layout when absent
  # (GOG places its stock config under __support/app/fallout2.cfg rather than
  # the install root). Existing user configs are left untouched.
  if [ ! -e "$DATA_DIR/fallout2.cfg" ] && [ ! -L "$DATA_DIR/fallout2.cfg" ]; then
    if [ -d "$DATA_DIR/data/sound/music" ]; then
      musicPath="data/sound/music/"
    else
      musicPath="sound/music/"
    fi
    if ! (
      set -o noclobber
      cat > "$DATA_DIR/fallout2.cfg" <<FALLOUT2_CONFIG
[system]
master_dat=master.dat
master_patches=data
critter_dat=critter.dat
critter_patches=data
language=english
free_space=0

[sound]
music_path1=$musicPath
music_path2=$musicPath
FALLOUT2_CONFIG
    ); then
      if [ ! -e "$DATA_DIR/fallout2.cfg" ]; then
        echo "Could not create $DATA_DIR/fallout2.cfg; Fallout 2 CE will use its defaults." >&2
      fi
    fi
  fi

  # Fallout 2 CE supports modern resolutions through f2_res.ini. Default to
  # fullscreen at the detected display resolution (falling back to 1280x720);
  # preserve any display settings the user already has.
  if [ ! -e "$DATA_DIR/f2_res.ini" ] && [ ! -L "$DATA_DIR/f2_res.ini" ]; then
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
      cat > "$DATA_DIR/f2_res.ini" <<FALLOUT2_RES
[MAIN]
SCR_WIDTH=$scrWidth
SCR_HEIGHT=$scrHeight
WINDOWED=0
FALLOUT2_RES
    ); then
      if [ ! -e "$DATA_DIR/f2_res.ini" ]; then
        echo "Could not create $DATA_DIR/f2_res.ini; Fallout 2 CE will use its defaults." >&2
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

  exec ${fallout2CE}/bin/fallout2-ce "$@"
'';

  settings = writeShellScriptBin "set-fallout-2-settings" ''
    exec ${python3}/bin/python3 ${../set-fallout-settings.py} --game fallout-2 "$@"
  '';
in
symlinkJoin {
  name = "fallout-2";
  paths = [
    launcher
    settings
  ];
  inherit meta;
}
