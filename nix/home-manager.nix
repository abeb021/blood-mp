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
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        home.packages = [ cfg.package ];
      }
      (lib.mkIf cfg.defaultForVideo {
        xdg.mimeApps.enable = lib.mkDefault true;
        xdg.mimeApps.defaultApplications = lib.genAttrs videoMimeTypes (_: lib.mkDefault desktopFile);
      })
    ]
  );
}
