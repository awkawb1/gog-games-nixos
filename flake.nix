{
  description = "GOG game derivations for NixOS";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    erosanix = {
      url = "github:emmanuelrosa/erosanix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, erosanix }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      erosanixLib = erosanix.lib.${system};
    in
    {
      packages.${system} = {
        dragon-age-origins = pkgs.callPackage ./dragon-age-origin/package.nix {
          inherit erosanixLib;
        };
        rollercoaster-tycoon-2 = pkgs.callPackage ./rollercoaster-tycoon-2/package.nix { };
        default = self.packages.${system}.dragon-age-origins;
      };

      apps.${system} = {
        dragon-age-origins = {
          type = "app";
          program = "${self.packages.${system}.dragon-age-origins}/bin/dragon-age-origins";
        };
        rollercoaster-tycoon-2 = {
          type = "app";
          program = "${self.packages.${system}.rollercoaster-tycoon-2}/bin/openrct2";
        };
        default = self.apps.${system}.dragon-age-origins;
      };

      devShells.${system}.default = pkgs.mkShell {
        shellHook = ''
          if [ -f .env ]; then
            set -a
            source .env
            set +a
          fi
        '';
      };
    };
}
