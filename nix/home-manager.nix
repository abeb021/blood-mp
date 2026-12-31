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
        through Home Manager's `xdg.mimeApps.defaultApplications` and
        `xdg.mimeApps.associations.added`.

        This option is opt-in and never enables `xdg.mimeApps` implicitly. It requires
        `xdg.mimeApps.enable = true` (evaluation fails otherwise). Associations are added
        with `lib.mkDefault`, so an explicit Home Manager choice for a MIME type wins. When
        `xdg.mimeApps` is enabled, Home Manager owns the entire
        `$XDG_CONFIG_HOME/mimeapps.list` and does not merge an existing unmanaged file; Home
        Manager backs up the old file as `mimeapps.list.hm-bak` on first activation.
        Declare any other required associations under `xdg.mimeApps` or keep this option
        disabled.
      '';
    };

    devBinary = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/you/src/blood-mp/build/blood-mp";
      description = ''
        Optional absolute path to a locally built binary from a checkout. When set, the
        `blood-mp` command and `blood-mp.desktop` entry (including file associations)
        exec that binary directly, so rebuilding the checkout with `scripts/dev build`
        updates the player, launchers and file handlers without a Home Manager switch.
        `blood-mp-dev` stays available as an alias. The wrapper does not copy the
        binary; the path must exist when the player is launched.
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
        home.packages = [ selectedPackage ];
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
            assertion = config.xdg.mimeApps.enable;
            message = "programs.blood-mp.defaultForVideo requires xdg.mimeApps.enable = true; enable xdg.mimeApps (Home Manager will own the whole mimeapps.list) or set programs.blood-mp.defaultForVideo = false.";
          }
        ];
      })
      (lib.mkIf (cfg.defaultForVideo && config.xdg.mimeApps.enable) {
        xdg.mimeApps = {
          defaultApplications = lib.genAttrs videoMimeTypes (_: lib.mkDefault desktopFile);
          associations.added = lib.genAttrs videoMimeTypes (_: lib.mkDefault [ desktopFile ]);
        };
      })
    ]
  );
}
