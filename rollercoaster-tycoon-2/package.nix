{
  lib,
  requireFile,
  runCommand,
  innoextract,
  openrct2,
  writeShellScriptBin,
}:
let
  # GOG ships this installer as "..._(76932).exe" / "..._(76932)-1.bin", but
  # Nix store paths can't contain parentheses, so the parens are dropped here.
  # Rename your downloaded files to match before running `nix-store --add-fixed`.
  setupExeName = "setup_rollercoaster_tycoon_2_triple_thrill_pack_2.01.043_wacky_worlds_patch_76932.exe";
  setupBinName = "setup_rollercoaster_tycoon_2_triple_thrill_pack_2.01.043_wacky_worlds_patch_76932-1.bin";

  gogInstructions = ''
    This package needs the GOG installer for "RollerCoaster Tycoon 2:
    Triple Thrill Pack" (base game + Wacky Worlds + Time Twister).

    It is DRM-free but not redistributable, so you need to supply your
    own copy:

      1. Download the offline installer from
         https://www.gog.com/game/rollercoaster_tycoon_2_triple_thrill_pack
      2. Rename the two downloaded files, dropping the "(76932)" parentheses
         (Nix store paths can't contain them), so they are named exactly:
           ${setupExeName}
           ${setupBinName}
      3. Add both renamed files to the Nix store:

           nix-store --add-fixed sha256 "${setupExeName}"
           nix-store --add-fixed sha256 "${setupBinName}"

      4. Re-run the build.
  '';

  rct2SetupExe = requireFile {
    name = setupExeName;
    sha256 = "ddf13af2f99478de72d59594c958a205a9616b9a4e0a9150caad75fe6fcc433d";
    message = gogInstructions;
  };

  rct2SetupBin = requireFile {
    name = setupBinName;
    sha256 = "60375c7a3f0fac8a61fc9fe52fbbf39dba8fe70fd5f4cd717e37bd58039e20fb";
    message = gogInstructions;
  };

  # Extracted RCT2 install (data/, objdata/, landscapes/, tracks/, scenarios/, rct2.exe, ...),
  # in the layout OpenRCT2 expects when pointed at an existing RCT2 install.
  rct2-data = runCommand "rct2-data" { nativeBuildInputs = [ innoextract ]; } ''
    mkdir -p src "$out"
    cp ${rct2SetupExe} "src/${setupExeName}"
    cp ${rct2SetupBin} "src/${setupBinName}"
    innoextract -d "$out" "src/${setupExeName}"
  '';
in
# A thin wrapper around the stock (binary-cached) openrct2 package, rather
# than overriding it with rct2Path: overriding bakes the data path into
# openrct2's own derivation, which changes its hash and forces a full
# from-source rebuild instead of reusing the prebuilt cache.nixos.org binary.
writeShellScriptBin "openrct2" ''
  exec ${openrct2}/bin/openrct2 --rct2-data-path=${rct2-data} "$@"
''
// {
  meta = with lib; {
    description = "RollerCoaster Tycoon 2: Triple Thrill Pack (GOG), run via OpenRCT2";
    homepage = "https://www.gog.com/game/rollercoaster_tycoon_2_triple_thrill_pack";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
