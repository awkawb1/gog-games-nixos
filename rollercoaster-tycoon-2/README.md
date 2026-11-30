# RollerCoaster Tycoon 2: Triple Thrill Pack (GOG) on NixOS

Runs RCT2 (base game + Wacky Worlds + Time Twister) through
[OpenRCT2](https://openrct2.org/), using the stock binary-cached
`openrct2` package pointed at data extracted from the GOG installer.

## Usage

The GOG installer is DRM-free but not redistributable, so `nix build`
can't fetch it for you - you supply your own copy via `requireFile`.
Run from the repo root (this game is one package in the repo's single
flake):

```
nix run .#rollercoaster-tycoon-2
```

The first attempt will fail with instructions (also below). Once the
two installer files are added to the store, re-run the same command.

1. Download the offline installer for "RollerCoaster Tycoon 2: Triple
   Thrill Pack" from
   https://www.gog.com/game/rollercoaster_tycoon_2_triple_thrill_pack
2. Rename the two downloaded files, dropping the `(76932)` parentheses
   (Nix store paths can't contain them), so they are named exactly:
   - `setup_rollercoaster_tycoon_2_triple_thrill_pack_2.01.043_wacky_worlds_patch_76932.exe`
   - `setup_rollercoaster_tycoon_2_triple_thrill_pack_2.01.043_wacky_worlds_patch_76932-1.bin`
3. Add both renamed files to the Nix store:
   ```
   nix-store --add-fixed sha256 "setup_rollercoaster_tycoon_2_triple_thrill_pack_2.01.043_wacky_worlds_patch_76932.exe"
   nix-store --add-fixed sha256 "setup_rollercoaster_tycoon_2_triple_thrill_pack_2.01.043_wacky_worlds_patch_76932-1.bin"
   ```
4. Re-run the build/run command.

Keep the downloaded installer files themselves outside this repo (they're
gitignored by pattern anyway) - `nix-store --add-fixed` is what makes them
available to the build, not having them checked into the repo.

## Notes

- Overriding `openrct2`'s own derivation with the RCT2 data path was
  avoided on purpose - it would change `openrct2`'s hash and force a
  from-source rebuild instead of reusing the prebuilt cache.nixos.org
  binary. Instead this wraps the stock binary in a shell script that
  passes `--rct2-data-path`.
