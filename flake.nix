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
        dao = pkgs.callPackage ./dragon-age-origins/package.nix {
          inherit erosanixLib;
        };
        rct2 = pkgs.callPackage ./rollercoaster-tycoon/rct2/package.nix { };
        rct3 = pkgs.callPackage ./rollercoaster-tycoon/rct3/package.nix {
          inherit erosanixLib;
        };
        anachronox = pkgs.callPackage ./anachronox/package.nix {
          inherit erosanixLib;
        };
        default = self.packages.${system}.dao;
      };

      apps.${system} = {
        dao = {
          type = "app";
          program = "${self.packages.${system}.dao}/bin/dragon-age-origins";
        };
        rct2 = {
          type = "app";
          program = "${self.packages.${system}.rct2}/bin/openrct2";
        };
        rct3 = {
          type = "app";
          program = "${self.packages.${system}.rct3}/bin/rollercoaster-tycoon-3";
        };
        anachronox = {
          type = "app";
          program = "${self.packages.${system}.anachronox}/bin/anachronox";
        };
        default = self.apps.${system}.dao;
      };

      devShells.${system}.default = pkgs.mkShell {
        buildInputs = [
          pkgs.just
          pkgs.python3
        ];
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
