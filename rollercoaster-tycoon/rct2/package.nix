{
  lib,
  lgogdownloader,
  innoextract,
  openrct2,
  gamemode,
  writeShellScriptBin,
}:
let
  # GOG's product slug for "RollerCoaster Tycoon 2: Triple Thrill Pack"
  # (product id 1207658957). Despite the game's GOG URL, the actual
  # gamename lgogdownloader expects is just "rollercoaster_tycoon_2" -
  # confirmed via `lgogdownloader --list=details` (the
  # "_triple_thrill_pack" bit only shows up in the installer's filename).
  # gogdb.org also confirms the installer is 2 parts (1 .exe + 1 .bin),
  # matching the find pattern below.
  gogGame = "rollercoaster_tycoon_2";
in
# A thin wrapper around the stock (binary-cached) openrct2 package, rather
# than overriding it with rct2Path: overriding bakes the data path into
# openrct2's own derivation, which changes its hash and forces a full
# from-source rebuild instead of reusing the prebuilt cache.nixos.org binary.
#
# The GOG installer is DRM-free but not redistributable, so - like
# dragon-age-origins's package.nix - it isn't fetched or extracted during
# `nix build`. By default it's downloaded with lgogdownloader the first
# time this runs (same GOG_LOGIN_METHOD as dragon-age-origins); set
# RCT2_INSTALLER_DIR to skip that and extract from files you already have
# instead.
writeShellScriptBin "openrct2" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/rct2-data"

  fail () {
    echo "$1" >&2
    exit 1
  }

  if [ ! -f "$DATA_DIR/rct2.exe" ]; then
    if [ -n "''${RCT2_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $RCT2_INSTALLER_DIR"
      installer=$(find "$RCT2_INSTALLER_DIR" -iname 'setup_rollercoaster_tycoon_2*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "RCT2_INSTALLER_DIR=$RCT2_INSTALLER_DIR has no setup_rollercoaster_tycoon_2*.exe in it."
      fi
    else
      if ! ${lgogdownloader}/bin/lgogdownloader --check-login-status >/dev/null 2>&1; then
        case "''${GOG_LOGIN_METHOD:-cli}" in
          browser|gui)
            echo "Not logged in to GOG - opening browser login"
            ${lgogdownloader}/bin/lgogdownloader --browser-login
            ;;
          *)
            echo "Not logged in to GOG - running CLI login"
            ${lgogdownloader}/bin/lgogdownloader --login
            ;;
        esac
      fi

      DL_DIR=$(mktemp -d)
      trap 'rm -rf "$DL_DIR"' EXIT

      # basegame_installers excludes DLC/extras/patches/language packs -
      # we only need the base installer exe + its .bin part.
      ok=0
      for attempt in 1 2 3; do
        if ${lgogdownloader}/bin/lgogdownloader --download --game "^${gogGame}$" --include basegame_installers --directory "$DL_DIR"; then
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
      installer=$(find "$DL_DIR" -iname 'setup_rollercoaster_tycoon_2*.exe')
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded GOG installer in $DL_DIR"
      fi
    fi

    rm -rf "$DATA_DIR"
    mkdir -p "$DATA_DIR"
    ${innoextract}/bin/innoextract --progress -d "$DATA_DIR" "$installer"
  fi

  exec ${gamemode}/bin/gamemoderun ${openrct2}/bin/openrct2 --rct2-data-path="$DATA_DIR" "$@"
''
// {
  meta = with lib; {
    description = "RollerCoaster Tycoon 2: Triple Thrill Pack (GOG), run via OpenRCT2";
    homepage = "https://www.gog.com/game/rollercoaster_tycoon_2_triple_thrill_pack";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
