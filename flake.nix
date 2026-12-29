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

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
