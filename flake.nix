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

      # Adds a .desktop entry (so the game shows up in app launchers) to an
      # existing package, without changing its $out/bin/* - symlinkJoin
      # merges the package's own outputs with a makeDesktopItem derivation.
      # `icon` isn't set per-game: the GOG installer (and any icon it
      # carries) isn't fetched until first run, not at `nix build` time, so
      # there's no redistributable game-specific icon available here to
      # point at - every entry falls back to the generic "applications-games"
      # icon most icon themes ship.
      mkDesktopEntry =
        {
          name,
          pkg,
          exec,
          desktopName,
          comment,
          categories,
        }:
        pkgs.symlinkJoin {
          inherit name;
          paths = [
            pkg
            (pkgs.makeDesktopItem {
              inherit name exec comment categories;
              desktopName = desktopName;
              icon = "applications-games";
            })
          ];
          meta = pkg.meta;
        };

      eschalonBookIOpenAL = pkgs.pkgsi686Linux.callPackage ./eschalon-book-i/openal-compat.nix { };
    in
    {
      packages.${system} = {
        dao = mkDesktopEntry {
          name = "dao";
          pkg = pkgs.callPackage ./dragon-age-origins/package.nix {
            inherit erosanixLib;
          };
          exec = "dragon-age-origins";
          desktopName = "Dragon Age: Origins";
          comment = "Dragon Age: Origins - Ultimate Edition (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        rct2 = mkDesktopEntry {
          name = "rct2";
          pkg = pkgs.callPackage ./rollercoaster-tycoon/rct2/package.nix {
            inherit erosanixLib;
          };
          exec = "openrct2";
          desktopName = "RollerCoaster Tycoon 2";
          comment = "RollerCoaster Tycoon 2: Triple Thrill Pack (GOG)";
          categories = [
            "Game"
            "Simulation"
          ];
        };
        rct3 = mkDesktopEntry {
          name = "rct3";
          pkg = pkgs.callPackage ./rollercoaster-tycoon/rct3/package.nix {
            inherit erosanixLib;
          };
          exec = "rollercoaster-tycoon-3";
          desktopName = "RollerCoaster Tycoon 3";
          comment = "RollerCoaster Tycoon 3: Complete Edition (GOG)";
          categories = [
            "Game"
            "Simulation"
          ];
        };
        anachronox = mkDesktopEntry {
          name = "anachronox";
          pkg = pkgs.callPackage ./anachronox/package.nix {
            inherit erosanixLib;
          };
          exec = "anachronox";
          desktopName = "Anachronox";
          comment = "Anachronox (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        morrowind = mkDesktopEntry {
          name = "morrowind";
          pkg = pkgs.callPackage ./morrowind/package.nix {
            inherit erosanixLib;
          };
          exec = "openmw";
          desktopName = "Morrowind";
          comment = "The Elder Scrolls III: Morrowind - GOTY Edition (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        rayman-origins = mkDesktopEntry {
          name = "rayman-origins";
          pkg = pkgs.callPackage ./rayman-origins/package.nix {
            inherit erosanixLib;
          };
          exec = "rayman-origins";
          desktopName = "Rayman Origins";
          comment = "Rayman Origins (GOG)";
          categories = [
            "Game"
            "ActionGame"
          ];
        };
        army-men = mkDesktopEntry {
          name = "army-men";
          pkg = pkgs.callPackage ./army-men/package.nix {
            inherit erosanixLib;
          };
          exec = "army-men";
          desktopName = "Army Men";
          comment = "Army Men (GOG)";
          categories = [
            "Game"
            "StrategyGame"
          ];
        };
        bioshock = mkDesktopEntry {
          name = "bioshock";
          pkg = pkgs.callPackage ./bioshock/package.nix {
            inherit erosanixLib;
          };
          exec = "bioshock";
          desktopName = "BioShock (Original)";
          comment = "BioShock (original, not Remastered) (GOG)";
          categories = [
            "Game"
            "ActionGame"
          ];
        };
        bioshock-2 = mkDesktopEntry {
          name = "bioshock-2";
          pkg = pkgs.callPackage ./bioshock-2/package.nix {
            inherit erosanixLib;
          };
          exec = "bioshock-2";
          desktopName = "BioShock 2";
          comment = "BioShock 2 (GOG)";
          categories = [
            "Game"
            "ActionGame"
          ];
        };
        call-of-cthulhu-dark-corners-of-the-earth = mkDesktopEntry {
          name = "call-of-cthulhu-dark-corners-of-the-earth";
          pkg = pkgs.callPackage ./call-of-cthulhu-dark-corners-of-the-earth/package.nix {
            inherit erosanixLib;
          };
          exec = "call-of-cthulhu-dark-corners-of-the-earth";
          desktopName = "Call of Cthulhu: Dark Corners of the Earth";
          comment = "Call of Cthulhu: Dark Corners of the Earth (GOG)";
          categories = [
            "Game"
            "ActionGame"
          ];
        };
        carmageddon-tdr-2000 = mkDesktopEntry {
          name = "carmageddon-tdr-2000";
          pkg = pkgs.callPackage ./carmageddon-tdr-2000/package.nix {
            inherit erosanixLib;
          };
          exec = "carmageddon-tdr-2000";
          desktopName = "Carmageddon TDR 2000";
          comment = "Carmageddon TDR 2000 (GOG)";
          categories = [
            "Game"
            "SportsGame"
          ];
        };
        beneath-a-steel-sky = mkDesktopEntry {
          name = "beneath-a-steel-sky";
          pkg = pkgs.callPackage ./beneath-a-steel-sky/package.nix { };
          exec = "beneath-a-steel-sky";
          desktopName = "Beneath a Steel Sky";
          comment = "Beneath a Steel Sky (GOG)";
          categories = [
            "Game"
            "AdventureGame"
          ];
        };
        day-of-the-tentacle-remastered = mkDesktopEntry {
          name = "day-of-the-tentacle-remastered";
          pkg = pkgs.callPackage ./day-of-the-tentacle-remastered/package.nix { };
          exec = "day-of-the-tentacle-remastered";
          desktopName = "Day of the Tentacle Remastered";
          comment = "Day of the Tentacle Remastered (GOG)";
          categories = [
            "Game"
            "AdventureGame"
          ];
        };
        deus-ex = mkDesktopEntry {
          name = "deus-ex";
          pkg = pkgs.callPackage ./deus-ex/goty/package.nix {
            inherit erosanixLib;
          };
          exec = "deus-ex";
          desktopName = "Deus Ex";
          comment = "Deus Ex: Game of the Year Edition (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        deus-ex-revision = mkDesktopEntry {
          name = "deus-ex-revision";
          pkg = pkgs.callPackage ./deus-ex/revision/package.nix {
            inherit erosanixLib;
          };
          exec = "deus-ex-revision";
          desktopName = "Deus Ex: Revision";
          comment = "Deus Ex: Revision (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        dex = mkDesktopEntry {
          name = "dex";
          pkg = pkgs.callPackage ./dex/package.nix { };
          exec = "dex";
          desktopName = "Dex";
          comment = "Dex (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        distraint = mkDesktopEntry {
          name = "distraint";
          pkg = pkgs.callPackage ./distraint/package.nix {
            inherit erosanixLib;
          };
          exec = "distraint";
          desktopName = "DISTRAINT: Deluxe Edition";
          comment = "DISTRAINT: Deluxe Edition (GOG)";
          categories = [
            "Game"
            "AdventureGame"
          ];
        };
        dragonsphere = mkDesktopEntry {
          name = "dragonsphere";
          pkg = pkgs.callPackage ./dragonsphere/package.nix { };
          exec = "dragonsphere";
          desktopName = "Dragonsphere";
          comment = "Dragonsphere (GOG)";
          categories = [
            "Game"
            "AdventureGame"
          ];
        };
        dungeons-2 = mkDesktopEntry {
          name = "dungeons-2";
          pkg = pkgs.callPackage ./dungeons-2/package.nix { };
          exec = "dungeons-2";
          desktopName = "Dungeons 2";
          comment = "Dungeons 2 (GOG)";
          categories = [
            "Game"
            "StrategyGame"
          ];
        };
        eschalon-book-i = mkDesktopEntry {
          name = "eschalon-book-i";
          pkg = pkgs.callPackage ./eschalon-book-i/package.nix {
            inherit eschalonBookIOpenAL;
          };
          exec = "eschalon-book-i";
          desktopName = "Eschalon: Book I";
          comment = "Eschalon: Book I (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        fallout = mkDesktopEntry {
          name = "fallout";
          pkg = pkgs.callPackage ./fallout/fallout-1/package.nix {
            falloutCE = pkgs.fallout-ce;
          };
          exec = "fallout";
          desktopName = "Fallout";
          comment = "Fallout (GOG, via Fallout Community Edition)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        fallout-2 = mkDesktopEntry {
          name = "fallout-2";
          pkg = pkgs.callPackage ./fallout/fallout-2/package.nix {
            fallout2CE = pkgs.fallout2-ce;
          };
          exec = "fallout-2";
          desktopName = "Fallout 2";
          comment = "Fallout 2 (GOG, via Fallout 2 Community Edition)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
        fallout-3 = mkDesktopEntry {
          name = "fallout-3";
          pkg = pkgs.callPackage ./fallout/fallout-3/package.nix {
            inherit erosanixLib;
          };
          exec = "fallout-3";
          desktopName = "Fallout 3: Game of the Year Edition";
          comment = "Fallout 3: Game of the Year Edition (GOG)";
          categories = [
            "Game"
            "RolePlaying"
          ];
        };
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
        morrowind = {
          type = "app";
          program = "${self.packages.${system}.morrowind}/bin/openmw";
        };
        rayman-origins = {
          type = "app";
          program = "${self.packages.${system}.rayman-origins}/bin/rayman-origins";
        };
        army-men = {
          type = "app";
          program = "${self.packages.${system}.army-men}/bin/army-men";
        };
        beneath-a-steel-sky = {
          type = "app";
          program = "${self.packages.${system}.beneath-a-steel-sky}/bin/beneath-a-steel-sky";
        };
        bioshock = {
          type = "app";
          program = "${self.packages.${system}.bioshock}/bin/bioshock";
        };
        bioshock-2 = {
          type = "app";
          program = "${self.packages.${system}.bioshock-2}/bin/bioshock-2";
        };
        call-of-cthulhu-dark-corners-of-the-earth = {
          type = "app";
          program = "${self.packages.${system}.call-of-cthulhu-dark-corners-of-the-earth}/bin/call-of-cthulhu-dark-corners-of-the-earth";
        };
        carmageddon-tdr-2000 = {
          type = "app";
          program = "${self.packages.${system}.carmageddon-tdr-2000}/bin/carmageddon-tdr-2000";
        };
        day-of-the-tentacle-remastered = {
          type = "app";
          program = "${self.packages.${system}.day-of-the-tentacle-remastered}/bin/day-of-the-tentacle-remastered";
        };
        deus-ex = {
          type = "app";
          program = "${self.packages.${system}.deus-ex}/bin/deus-ex";
        };
        deus-ex-revision = {
          type = "app";
          program = "${self.packages.${system}.deus-ex-revision}/bin/deus-ex-revision";
        };
        dex = {
          type = "app";
          program = "${self.packages.${system}.dex}/bin/dex";
        };
        distraint = {
          type = "app";
          program = "${self.packages.${system}.distraint}/bin/distraint";
        };
        dragonsphere = {
          type = "app";
          program = "${self.packages.${system}.dragonsphere}/bin/dragonsphere";
        };
        dungeons-2 = {
          type = "app";
          program = "${self.packages.${system}.dungeons-2}/bin/dungeons-2";
        };
        eschalon-book-i = {
          type = "app";
          program = "${self.packages.${system}.eschalon-book-i}/bin/eschalon-book-i";
        };
        fallout = {
          type = "app";
          program = "${self.packages.${system}.fallout}/bin/fallout";
        };
        fallout-2 = {
          type = "app";
          program = "${self.packages.${system}.fallout-2}/bin/fallout-2";
        };
        fallout-3 = {
          type = "app";
          program = "${self.packages.${system}.fallout-3}/bin/fallout-3";
        };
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
