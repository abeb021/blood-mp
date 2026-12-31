{
  description = "blood-mp — Blood Media Player: a fast, native libmpv-based media player written in Blood";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      nixosModule = import ./nix/nixos.nix { inherit self; };
      homeManagerModule = import ./nix/home-manager.nix { inherit self; };
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          blood-mp = pkgs.callPackage ./nix/package.nix { };
        in
        {
          inherit blood-mp;
          default = blood-mp;
        }
      );

      devShells = forAllSystems (
        pkgs:
        let
          blood = pkgs.callPackage ./nix/blood.nix { };
        in
        {
          default = pkgs.callPackage ./nix/devshell.nix { inherit blood; };
        }
      );

      nixosModules = {
        default = nixosModule;
        blood-mp = nixosModule;
      };

      homeManagerModules = {
        default = homeManagerModule;
        blood-mp = homeManagerModule;
      };

      checks = forAllSystems (pkgs: {
        module-eval = import ./nix/module-tests.nix { inherit pkgs; };
      });

      formatter = forAllSystems (
        pkgs:
        pkgs.writeShellScriptBin "nixfmt" ''
          if [ "$#" -eq 0 ]; then
            set -- .
          fi
          exec ${pkgs.nixfmt}/bin/nixfmt "$@"
        ''
      );
    };
}
