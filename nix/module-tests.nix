{ pkgs }:

let
  inherit (pkgs) lib;
  videoMimeTypes = import ./mime.nix;
  desktopFile = "blood-mp.desktop";

  dummyPackage = pkgs.writeText "blood-mp-test-package" "";
  stubSelf = {
    packages = lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (_: {
      default = dummyPackage;
    });
  };

  hmModule = import ./home-manager.nix { self = stubSelf; };

  # Same type as Home Manager's xdg.mimeApps list options.
  strListOrSingleton =
    lib.types.coercedTo (lib.types.either (lib.types.listOf lib.types.str) lib.types.str) lib.toList
      (lib.types.listOf lib.types.str);

  # Mirrors the Home Manager option types used by the module without adding a
  # Home Manager flake input.
  stubModule = { lib, ... }: {
    options = {
      xdg.mimeApps = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        defaultApplications = lib.mkOption {
          type = lib.types.attrsOf strListOrSingleton;
          default = { };
        };
        associations.added = lib.mkOption {
          type = lib.types.attrsOf strListOrSingleton;
          default = { };
        };
      };
      home.packages = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
      };
      assertions = lib.mkOption {
        type = lib.types.listOf lib.types.unspecified;
        default = [ ];
      };
    };
  };

  evalHM =
    extra:
    lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        stubModule
        hmModule
        extra
      ];
    };

  defaultResult = evalHM { };
  defaultOk =
    defaultResult.config.programs.blood-mp.defaultForVideo == false
    && defaultResult.config.xdg.mimeApps.defaultApplications == { }
    && defaultResult.config.xdg.mimeApps.associations.added == { }
    && defaultResult.config.home.packages == [ ];

  enabled = evalHM {
    xdg.mimeApps.enable = true;
    programs.blood-mp = {
      enable = true;
      defaultForVideo = true;
    };
  };
  registersAll =
    mime:
    enabled.config.xdg.mimeApps.defaultApplications.${mime} == [ desktopFile ]
    && enabled.config.xdg.mimeApps.associations.added.${mime} == [ desktopFile ];
  enabledOk =
    lib.all registersAll videoMimeTypes
    && lib.all (a: a.assertion) enabled.config.assertions
    && lib.any (p: p.name == "blood-mp-test-package") enabled.config.home.packages;

  overridden = evalHM {
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "video/mp4" = "mpv.desktop";
        "video/webm" = [ "vlc.desktop" ];
      };
      associations.added = {
        "video/mp4" = [
          "vlc-2.desktop"
          desktopFile
        ];
        "video/ogg" = "firefox.desktop";
      };
    };
    programs.blood-mp = {
      enable = true;
      defaultForVideo = true;
    };
  };
  overriddenOk =
    overridden.config.xdg.mimeApps.defaultApplications."video/mp4" == [ "mpv.desktop" ]
    && overridden.config.xdg.mimeApps.defaultApplications."video/webm" == [ "vlc.desktop" ]
    &&
      overridden.config.xdg.mimeApps.defaultApplications."video/x-matroska" == [
        desktopFile
      ]
    &&
      overridden.config.xdg.mimeApps.associations.added."video/mp4" == [
        "vlc-2.desktop"
        desktopFile
      ]
    && overridden.config.xdg.mimeApps.associations.added."video/ogg" == [ "firefox.desktop" ]
    &&
      overridden.config.xdg.mimeApps.associations.added."video/x-matroska" == [
        desktopFile
      ];

  missingXdg = evalHM {
    programs.blood-mp = {
      enable = true;
      defaultForVideo = true;
    };
  };
  missingXdgOk =
    lib.any (a: a.assertion == false) missingXdg.config.assertions
    && missingXdg.config.xdg.mimeApps.defaultApplications == { }
    && missingXdg.config.xdg.mimeApps.associations.added == { };

  badDev = evalHM {
    programs.blood-mp = {
      enable = true;
      devBinary = "relative/blood-mp";
    };
  };
  badDevOk =
    lib.any (a: a.assertion == false) badDev.config.assertions
    && lib.any (p: p.name == "blood-mp-dev") badDev.config.home.packages;

  goodDev = evalHM {
    programs.blood-mp = {
      enable = true;
      devBinary = "/abs/blood-mp";
    };
  };
  goodDevOk =
    lib.all (a: a.assertion) goodDev.config.assertions
    && lib.any (p: p.name == "blood-mp-dev") goodDev.config.home.packages;

in
assert lib.assertMsg defaultOk "defaultForVideo should be disabled by default";
assert lib.assertMsg enabledOk
  "defaultForVideo should register default and added associations for every video MIME type";
assert lib.assertMsg overriddenOk
  "explicit xdg.mimeApps values should override the module defaults";
assert lib.assertMsg missingXdgOk
  "defaultForVideo should fail its assertion when xdg.mimeApps is disabled";
assert lib.assertMsg badDevOk "relative devBinary should fail its assertion";
assert lib.assertMsg goodDevOk "absolute devBinary should pass and select the wrapper package";
pkgs.writeText "blood-mp-module-eval-pass" "ok"
