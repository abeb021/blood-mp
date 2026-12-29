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
        Whether to register blood-mp as the default handler for common video MIME types
        through `xdg.mime.defaultApplications`. This requires `xdg.mime.enable = true`
        (the NixOS default); evaluation fails if this option is enabled while
        `xdg.mime` is disabled.

        Associations are set with `lib.mkDefault`, so an explicit NixOS module choice
        for a MIME type wins. User-level `~/.config/mimeapps.list` still takes precedence
        under the XDG MIME spec. Set to false to install only the package.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        environment.systemPackages = [ cfg.package ];
      }
      (lib.mkIf cfg.defaultForVideo {
        assertions = [
          {
            assertion = config.xdg.mime.enable;
            message = "programs.blood-mp.defaultForVideo requires xdg.mime.enable = true; enable xdg.mime or set programs.blood-mp.defaultForVideo = false.";
          }
        ];
      })
      (lib.mkIf (cfg.defaultForVideo && config.xdg.mime.enable) {
        xdg.mime.defaultApplications = lib.genAttrs videoMimeTypes (_: lib.mkDefault desktopFile);
      })
    ]
  );
}
