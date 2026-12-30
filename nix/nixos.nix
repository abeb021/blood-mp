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

    devBinary = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/you/src/blood-mp/build/blood-mp";
      description = ''
        Optional absolute path to a locally built binary from a checkout. When set, the
        system `blood-mp` command and `blood-mp.desktop` entry (including MIME handlers)
        exec that binary directly, so rebuilding the checkout with `scripts/dev build`
        updates them without a system rebuild. `blood-mp-dev` stays available as an
        alias. The wrapper does not copy the binary; the path must exist at launch.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    let
      selectedPackage =
        if cfg.devBinary != null then
          (import ./dev-package.nix { inherit lib pkgs; }) { devBinary = cfg.devBinary; }
        else
          cfg.package;
    in
    lib.mkMerge [
      {
        environment.systemPackages = [ selectedPackage ];
      }
      (lib.mkIf (cfg.devBinary != null) {
        assertions = [
          {
            assertion = lib.hasPrefix "/" cfg.devBinary;
            message = "programs.blood-mp.devBinary must be an absolute path (got `${cfg.devBinary}`).";
          }
        ];
      })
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
