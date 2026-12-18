{
  lib,
  lgogdownloader,
  innoextract,
  scummvm,
  xdg-utils,
  gamemode,
  writeShellScriptBin,
  scummvmArgs ? [
    "--fullscreen"
    "--aspect-ratio"
  ],
}:
let
  # GOG's product id is 1207658695; gamename is "beneath_a_steel_sky"
  # (confirmed via `lgogdownloader --list=details`). GOG ships both a
  # Windows Inno Setup installer (setup_beneath_a_steel_sky_1.0_(20270).exe,
  # 87 MiB) and a Linux MojoSetup installer (100 MiB) - both just wrap
  # the same DOS data files (sky.dnr, sky.dsk, sky.cpt) with an older
  # bundled ScummVM, so we pass `--platform windows` to download only
  # the single Windows .exe and unpack it with innoextract.
  gogGame = "beneath_a_steel_sky";

  meta = with lib; {
    description = "Beneath a Steel Sky (GOG), run via ScummVM";
    homepage = "https://www.gog.com/game/beneath_a_steel_sky";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
in
# A thin wrapper around the stock (binary-cached) scummvm package, same
# pattern as rct2 (openrct2) and morrowind (openmw). Named after the
# game (`beneath-a-steel-sky`) rather than `scummvm` so installing
# multiple ScummVM-based games into a profile won't collide on
# `$out/bin/scummvm` or shadow the standalone ScummVM binary.
#
# No `useWine` fallback is needed here: the GOG installer only delivers
# plain DOS data files (`sky.dnr`, `sky.dsk`, `sky.cpt`) with no
# Windows registry or [Run] script dependencies.
#
# The GOG installer isn't fetched during `nix build`. By default it's
# downloaded with lgogdownloader on first run (same GOG_LOGIN_METHOD as
# the other games); set BENEATH_A_STEEL_SKY_INSTALLER_DIR to skip that
# and extract from a file you already have instead.
writeShellScriptBin "beneath-a-steel-sky" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/beneath-a-steel-sky-data"

  fail () {
    echo "$1" >&2
    exit 1
  }

  skyDir=$(find "$DATA_DIR" -iname 'sky.dsk' -exec dirname {} \; 2>/dev/null | head -n1)

  if [ -z "$skyDir" ]; then
    if [ -n "''${BENEATH_A_STEEL_SKY_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $BENEATH_A_STEEL_SKY_INSTALLER_DIR"
      installer=$(find "$BENEATH_A_STEEL_SKY_INSTALLER_DIR" -iname 'setup_beneath_a_steel_sky*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "BENEATH_A_STEEL_SKY_INSTALLER_DIR=$BENEATH_A_STEEL_SKY_INSTALLER_DIR has no setup_beneath_a_steel_sky*.exe in it."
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
      trap 'rm -rf "$DL_DIR"' EXIT

      # `--platform windows` avoids downloading GOG's separate 100 MiB
      # Linux .sh installer alongside the Windows .exe (lgogdownloader
      # defaults to w+l). `basegame_installers` excludes extras (comic,
      # manuals, wallpapers, avatars).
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
        fail "Failed to download the GOG installer after 3 attempts."
      fi

      # No -maxdepth: lgogdownloader nests files under a
      # $DL_DIR/<gamename>/ subdirectory.
      installer=$(find "$DL_DIR" -iname 'setup_beneath_a_steel_sky*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded GOG installer in $DL_DIR"
      fi
    fi

    rm -rf "$DATA_DIR"
    mkdir -p "$DATA_DIR"
    if ! ${innoextract}/bin/innoextract --progress -d "$DATA_DIR" "$installer"; then
      rm -rf "$DATA_DIR"
      fail "innoextract failed to unpack $installer."
    fi

    skyDir=$(find "$DATA_DIR" -iname 'sky.dsk' -exec dirname {} \; 2>/dev/null | head -n1)
    if [ -z "$skyDir" ]; then
      rm -rf "$DATA_DIR"
      fail "Extracted installer but could not find sky.dsk under $DATA_DIR."
    fi
  fi

  exec ${gamemode}/bin/gamemoderun ${scummvm}/bin/scummvm \
    ${lib.escapeShellArgs scummvmArgs} \
    --path="$skyDir" \
    "$@" \
    sky:sky
''
// {
  inherit meta;
}
