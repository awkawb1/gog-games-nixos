{
  lib,
  lgogdownloader,
  innoextract,
  openmw,
  gamemode,
  writeShellScriptBin,
}:
let
  # GOG's product id is 1435828767; its API-reported slug is
  # "the_elder_scrolls_iii_morrowind_goty_edition_game". Not yet
  # confirmed against a real `lgogdownloader --list=details` run
  # whether lgogdownloader's actual gamename matches that exactly or
  # drops the "_game" suffix (RCT2's gamename turned out to differ
  # from its installer-filename/URL-slug suffix the same way) - if
  # downloads fail with "game not found", this is the first thing to
  # check.
  gogGame = "the_elder_scrolls_iii_morrowind_goty_edition_game";
in
# A thin wrapper around the stock (binary-cached) openmw package, rather
# than overriding it with a data path: overriding bakes the data path
# into openmw's own derivation, which changes its hash and forces a
# from-source rebuild instead of reusing the prebuilt cache.nixos.org
# binary. Same pattern as rollercoaster-tycoon/rct2's openrct2 wrapper.
#
# The GOG installer is DRM-free but not redistributable, so - like
# rct2 - it isn't fetched or extracted during `nix build`. By default
# it's downloaded with lgogdownloader the first time this runs (same
# GOG_LOGIN_METHOD as the other games); set MORROWIND_INSTALLER_DIR to
# skip that and extract from files you already have instead.
writeShellScriptBin "openmw" ''
  set -e

  DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/morrowind-data"

  fail () {
    echo "$1" >&2
    exit 1
  }

  # Status: unverified - this package was written without a real
  # install. The exact path innoextract reproduces the installer's
  # {app} layout at isn't confirmed, so this searches for Morrowind.esm
  # rather than assuming a fixed "Data Files" subdirectory.
  dataFilesDir=$(find "$DATA_DIR" -iname 'Morrowind.esm' -exec dirname {} \; 2>/dev/null | head -n1)

  if [ -z "$dataFilesDir" ]; then
    if [ -n "''${MORROWIND_INSTALLER_DIR:-}" ]; then
      echo "Using local installer files from $MORROWIND_INSTALLER_DIR"
      installer=$(find "$MORROWIND_INSTALLER_DIR" -iname 'setup_the_elder_scrolls_iii_morrowind*.exe' | head -n1)
      if [ -z "$installer" ]; then
        fail "MORROWIND_INSTALLER_DIR=$MORROWIND_INSTALLER_DIR has no setup_the_elder_scrolls_iii_morrowind*.exe in it."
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

      # basegame_installers excludes extras/soundtrack/manuals - we
      # only need the base installer exe + its .bin part.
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
      installer=$(find "$DL_DIR" -iname 'setup_the_elder_scrolls_iii_morrowind*.exe')
      if [ -z "$installer" ]; then
        fail "Could not find the downloaded GOG installer in $DL_DIR"
      fi
    fi

    rm -rf "$DATA_DIR"
    mkdir -p "$DATA_DIR"
    ${innoextract}/bin/innoextract --progress -d "$DATA_DIR" "$installer"

    dataFilesDir=$(find "$DATA_DIR" -iname 'Morrowind.esm' -exec dirname {} \; 2>/dev/null | head -n1)
    if [ -z "$dataFilesDir" ]; then
      fail "Extracted installer but could not find Morrowind.esm under $DATA_DIR."
    fi
  fi

  # GOTY edition bundles both expansions - Tribunal.esm/Bloodmoon.esm
  # are expected alongside Morrowind.esm in the same data directory.
  #
  # --fallback-archive is required - confirmed via a real run that
  # OpenMW does NOT auto-scan --data-local for .bsa archives; its
  # default ("fallback-archive", not a real file) silently loads none
  # of them, leaving every texture/icon that lives inside the BSAs
  # (not as loose files) failing with "Resource ... not found" even
  # though the archives are right there and genuinely contain them
  # (verified with `bsatool list`).
  exec ${gamemode}/bin/gamemoderun ${openmw}/bin/openmw \
    --data-local="$dataFilesDir" \
    --content Morrowind.esm \
    --content Tribunal.esm \
    --content Bloodmoon.esm \
    --fallback-archive=Morrowind.bsa \
    --fallback-archive=Tribunal.bsa \
    --fallback-archive=Bloodmoon.bsa \
    "$@"
''
// {
  meta = with lib; {
    description = "The Elder Scrolls III: Morrowind - GOTY Edition (GOG), run via OpenMW";
    homepage = "https://www.gog.com/game/the_elder_scrolls_iii_morrowind_goty_edition";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
