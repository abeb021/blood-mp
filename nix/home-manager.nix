{ self }:

{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.blood-mp;
  videoMimeTypes = import ./mime.nix;
  desktopFile = "blood-mp.desktop";
in
{
  options.programs.blood-mp = {
    enable = lib.mkEnableOption "Blood Media Player";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      description = "The blood-mp package to install.";
    };

    defaultForVideo = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to register blood-mp as the default handler for common video MIME types.
        Existing user or module associations take precedence because these are set as
        defaults.
      '';
    };

    devBinary = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/you/src/blood-mp/build/blood-mp";
      description = ''
        Optional path to a locally built binary from a checkout. When set, a
        `blood-mp-dev` command runs that binary directly, so rebuilding the checkout
        with `scripts/dev build` does not require a Home Manager switch.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        home.packages = [ cfg.package ];
      }
      (lib.mkIf (cfg.devBinary != null) {
        home.packages = [
          (pkgs.writeShellScriptBin "blood-mp-dev" ''
            exec ${lib.escapeShellArg cfg.devBinary} "$@"
          '')
        ];
      })
      (lib.mkIf cfg.defaultForVideo {
        xdg.mimeApps.enable = lib.mkDefault true;
        xdg.mimeApps.defaultApplications = lib.genAttrs videoMimeTypes (_: lib.mkDefault desktopFile);
      })
    ]
  );
}
