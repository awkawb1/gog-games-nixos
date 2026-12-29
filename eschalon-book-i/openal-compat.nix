{
  lib,
  openal-soft,
}:
openal-soft.overrideAttrs (
  finalAttrs: previousAttrs:
  {
    # The 32-bit game calls dlopen() with the old 4-byte stack alignment.
    # Rebuild current OpenAL with realigning entry points rather than
    # shipping an obsolete audio library.
    NIX_CFLAGS_COMPILE =
      lib.concatStringsSep " " (
        lib.filter (flag: flag != "") [
          (previousAttrs.NIX_CFLAGS_COMPILE or "")
          "-mstackrealign"
          "-mincoming-stack-boundary=2"
        ]
      );

    postInstall = (previousAttrs.postInstall or "") + ''
      # The game probes these pre-SONAME-1 names during dlopen().
      ln -s libopenal.so.1 "$out/lib/libopenal.so.0"
      ln -s libopenal.so.1 "$out/lib/libopenal.so.0.0.8"
    '';
  }
)
