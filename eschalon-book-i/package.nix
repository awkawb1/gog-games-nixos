{
  lib,
  lgogdownloader,
  libarchive,
  xdg-utils,
  buildFHSEnv,
  writeShellScript,
  writeShellScriptBin,
  eschalonBookIOpenAL,
}:
let
  gogGame = "eschalon_book_i";
  version = "2.0.0.5";

  meta = with lib; {
    description = "Eschalon: Book I (GOG), native Linux build";
    homepage = "https://www.gog.com/game/eschalon_book_i";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };

  runtimePkgs =
    pkgs: with pkgs; [
      alsa-lib
      alsa-plugins
      freetype
      libGLU
      libglvnd
      libpulseaudio
      libx11
      libxext
      libxxf86vm
      stdenv.cc.cc.lib
      systemdLibs
      zlib
    ];

  runInFhs = buildFHSEnv {
    pname = "eschalon-book-i-fhs";
    inherit version;
    multiArch = true;

    targetPkgs =
      pkgs:
      [
        pkgs.bash
        pkgs.coreutils
        pkgs.util-linux
      ]
      ++ (runtimePkgs pkgs);

    multiPkgs = pkgs: (runtimePkgs pkgs) ++ [ eschalonBookIOpenAL ];

    runScript = writeShellScript "eschalon-book-i-run" ''
      set -e
      gameDir="$1"
      shift
      cd "$gameDir"
      export LD_LIBRARY_PATH="${eschalonBookIOpenAL}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      exec ./start.sh "$@"
    '';
  };
in
writeShellScriptBin "eschalon-book-i" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/eschalon-book-i-data"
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

  gameExe="$DATA_DIR/game/Eschalon Book I"
  if [ ! -f "$DATA_DIR/start.sh" ] || \
     [ ! -f "$gameExe" ] || \
     [ ! -d "$DATA_DIR/game/data" ]; then
    if [ -n "''${ESCHALON_BOOK_I_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $ESCHALON_BOOK_I_INSTALLER_DIR"
      installer=$(find "$ESCHALON_BOOK_I_INSTALLER_DIR" -iname 'gog_eschalon_book_i_*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "ESCHALON_BOOK_I_INSTALLER_DIR=$ESCHALON_BOOK_I_INSTALLER_DIR has no gog_eschalon_book_i_*.sh installer in it."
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

      # Use only GOG's Linux installer; the product also has a Windows
      # installer and separate extras.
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
      installer=$(find "$DL_DIR" -iname 'gog_eschalon_book_i_*.sh' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded Eschalon: Book I Linux installer in $DL_DIR"
      fi
    fi

    # Extract the Linux game into a staging directory and only replace the
    # cache after confirming that the launcher and native binary are present.
    STAGE_DIR="$DATA_DIR.incomplete.$$"
    rm -rf "$STAGE_DIR"
    mkdir -p "$STAGE_DIR"
    echo "Extracting $installer..."
    if ! ${libarchive}/bin/bsdtar --strip-components=2 -xf "$installer" -C "$STAGE_DIR" data/noarch; then
      fail "bsdtar failed to unpack $installer."
    fi

    gameExe="$STAGE_DIR/game/Eschalon Book I"
    if [ ! -f "$STAGE_DIR/start.sh" ] || \
       [ ! -f "$gameExe" ] || \
       [ ! -d "$STAGE_DIR/game/data" ] || \
       [ ! -f "$STAGE_DIR/game/aoss" ]; then
      fail "Extracted installer but could not find start.sh, game data, and the Eschalon: Book I Linux binary under $STAGE_DIR."
    fi
    chmod +x "$STAGE_DIR/start.sh" "$STAGE_DIR/game/aoss" "$gameExe"

    rm -rf "$DATA_DIR"
    mv "$STAGE_DIR" "$DATA_DIR"
    STAGE_DIR=""
  fi

  # EXIT traps do not run across `exec`, so remove the download temp first.
  if [ -n "$DL_DIR" ]; then
    rm -rf "$DL_DIR"
    DL_DIR=""
  fi

  # In the native Linux build, fullscreen keyboard input fails under the
  # user's COSMIC/XWayland setup; screen mode 2 (windowed) restores it.
  # Seed the config for a fresh profile only, leaving existing preferences
  # untouched.
  gameConfigDir="$HOME/Eschalon Book 1 Saved Games"
  gameConfig="$gameConfigDir/eschalon.cfg"
  if [ ! -e "$gameConfig" ] && [ ! -L "$gameConfig" ]; then
    mkdir -p "$gameConfigDir"
    if ! (
      set -o noclobber
      cat > "$gameConfig" <<'ESCHALON_CONFIG'
; Renderer - [1] DirectX, [2] OpenGL
2
; Color Depth - [16] 16-bit, [32] 32-bit
32
; Screen Mode - [1] Full-screen, [2] Windowed
2
; Screen Refresh Rate (Hz)
60
ESCHALON_CONFIG
    ); then
      [ -e "$gameConfig" ] || fail "Could not create $gameConfig."
    fi
  fi

  exec ${runInFhs}/bin/eschalon-book-i-fhs "$DATA_DIR" "$@"
''
// {
  inherit meta;
}
