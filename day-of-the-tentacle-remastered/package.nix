{
  lib,
  lgogdownloader,
  libarchive,
  xdg-utils,
  gamemode,
  buildFHSEnv,
  writeShellScript,
  writeShellScriptBin,
  dottArgs ? [ ],
}:
let
  # GOG's product id is 1456922969; gamename is
  # "day_of_the_tentacle_remastered" (confirmed via
  # `lgogdownloader --list=details`). The native Linux installer
  # (`gog_day_of_the_tentacle_remastered_2.1.0.2.sh`, version
  # `1.4.1 (gog-2)`, ~2.15 GiB) is a MojoSetup archive whose zip
  # payload unpacks cleanly via `bsdtar` (exit 0, no zip-offset
  # warning exit code like `unzip`).
  gogGame = "day_of_the_tentacle_remastered";

  meta = with lib; {
    description = "Day of the Tentacle Remastered (GOG), native Linux build";
    homepage = "https://www.gog.com/game/day_of_the_tentacle_remastered";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };

  # The GOG Linux release ships an unstripped 32-bit x86 (`i386`,
  # `/lib/ld-linux.so.2`) binary (`Dott`) alongside bundled 32-bit
  # `libfmod.so.8` (`RPATH=$ORIGIN/lib`), dynamically linked against
  # `libGL.so.1` and `dlopen()`ing 32-bit X11, PulseAudio/ALSA, and
  # libudev at runtime. Running it inside `buildFHSEnv` keeps the
  # cached `~/.cache` files completely unpatched (so they don't break
  # when Nix store glibc paths change after GC) while exposing both
  # `/lib/ld-linux.so.2` and NixOS's `/run/opengl-driver-32`.
  runInFhs = buildFHSEnv {
    pname = "day-of-the-tentacle-remastered-fhs";
    version = "1.4.1";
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

    runScript = writeShellScript "day-of-the-tentacle-remastered-run" ''
      set -e
      gameDir="$1"
      shift
      cd "$gameDir"
      exec gamemoderun ./Dott "$@"
    '';
  };
in
# Native Linux launcher for Day of the Tentacle Remastered (no Wine).
# The GOG installer isn't fetched during `nix build` - by default it's
# downloaded with lgogdownloader (`--platform linux`) on first run
# (same GOG_LOGIN_METHOD as the other games) and extracted into
# `~/.cache/day-of-the-tentacle-remastered-data`; set
# DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR to skip downloading and
# unpack a `.sh` installer you already have instead.
writeShellScriptBin "day-of-the-tentacle-remastered" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/day-of-the-tentacle-remastered-data"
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

  gameDir=$(find "$DATA_DIR" -type f -name 'Dott' -exec dirname {} \; 2>/dev/null | head -n1)

  if [ -z "$gameDir" ] || [ ! -f "$gameDir/tenta.cle" ]; then
    if [ -n "''${DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR"
      installer=$(find "$DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR" -iname '*day_of_the_tentacle_remastered*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR=$DAY_OF_THE_TENTACLE_REMASTERED_INSTALLER_DIR has no *day_of_the_tentacle_remastered*.sh in it."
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
      # excludes wallpaper extras.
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
      installer=$(find "$DL_DIR" -iname '*day_of_the_tentacle_remastered*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded GOG Linux installer in $DL_DIR"
      fi
    fi

    # Extract into a sibling staging dir and move into place atomically
    # so an interrupted extraction (tenta.cle is ~2.7 GB) never leaves
    # a half-unpacked cache directory behind.
    STAGE_DIR="$DATA_DIR.incomplete.$$"
    rm -rf "$STAGE_DIR"
    mkdir -p "$STAGE_DIR"
    echo "Extracting $installer..."
    if ! ${libarchive}/bin/bsdtar --strip-components=2 -xf "$installer" -C "$STAGE_DIR" data/noarch; then
      fail "bsdtar failed to unpack $installer."
    fi

    gameDir=$(find "$STAGE_DIR" -type f -name 'Dott' -exec dirname {} \; 2>/dev/null | head -n1)
    if [ -z "$gameDir" ] || [ ! -f "$gameDir/tenta.cle" ]; then
      fail "Extracted installer but could not find Dott and tenta.cle under $STAGE_DIR."
    fi
    chmod +x "$gameDir/Dott"

    rm -rf "$DATA_DIR"
    mv "$STAGE_DIR" "$DATA_DIR"
    STAGE_DIR=""
    gameDir=$(find "$DATA_DIR" -type f -name 'Dott' -exec dirname {} \; 2>/dev/null | head -n1)

    # Explicitly remove the downloaded archive before `exec` replaces
    # the shell (EXIT traps do not run across `exec`).
    if [ -n "$DL_DIR" ]; then
      rm -rf "$DL_DIR"
      DL_DIR=""
    fi
  fi

  exec ${runInFhs}/bin/day-of-the-tentacle-remastered-fhs "$gameDir" \
    ${lib.escapeShellArgs dottArgs} \
    "$@"
''
// {
  inherit meta;
}
