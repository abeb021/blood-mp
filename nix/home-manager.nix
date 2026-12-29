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
      default = false;
      description = ''
        Whether to register blood-mp as the default handler for common video MIME types
        through Home Manager's `xdg.mimeApps.defaultApplications`.

        This option is opt-in and never enables `xdg.mimeApps` implicitly. It requires
        `xdg.mimeApps.enable = true` (evaluation fails otherwise). When `xdg.mimeApps` is
        enabled, Home Manager owns the entire `$XDG_CONFIG_HOME/mimeapps.list` and does not
        merge an existing unmanaged file; Home Manager backs up the old file as
        `mimeapps.list.hm-bak` on first activation. Declare any other required associations
        under `xdg.mimeApps` or keep this option disabled.
      '';
    };

    devBinary = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/you/src/blood-mp/build/blood-mp";
      description = ''
        Optional absolute path to a locally built binary from a checkout. When set, a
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
        assertions = [
          {
            assertion = lib.hasPrefix "/" cfg.devBinary;
            message = "programs.blood-mp.devBinary must be an absolute path (got `${cfg.devBinary}`).";
          }
        ];
        home.packages = [
          (pkgs.writeShellScriptBin "blood-mp-dev" ''
            exec ${lib.escapeShellArg cfg.devBinary} "$@"
          '')
        ];
      })
      (lib.mkIf cfg.defaultForVideo {
        assertions = [
          {
            assertion = config.xdg.mimeApps.enable;
            message = "programs.blood-mp.defaultForVideo requires xdg.mimeApps.enable = true; enable xdg.mimeApps (Home Manager will own the whole mimeapps.list) or set programs.blood-mp.defaultForVideo = false.";
          }
        ];
      })
      (lib.mkIf (cfg.defaultForVideo && config.xdg.mimeApps.enable) {
        xdg.mimeApps.defaultApplications = lib.genAttrs videoMimeTypes (_: lib.mkDefault desktopFile);
      })
    ]
  );
}
