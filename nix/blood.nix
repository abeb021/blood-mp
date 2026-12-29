{
  lib,
  stdenv,
  fetchurl,
  proot,
}:

let
  # Single source of truth for the compiler version: workspace.blood (`toolchain: "0.0.26"`).
  toolchain = builtins.head (
    builtins.match ''.*toolchain: "([0-9]+\.[0-9]+\.[0-9]+)".*'' (builtins.readFile ../workspace.blood)
  );

  host =
    {
      x86_64-linux = {
        name = "linux-x86_64";
        loader = "/lib64";
        hash = "sha256-SNhVlUCDERKuNdVpnbmQ7sUXZWbu6OOsKVBf005iweY=";
      };
      aarch64-linux = {
        name = "linux-arm64";
        loader = "/lib";
        hash = "sha256-Xft1E8lRuAaqMsr2wr/t79B+UJVxY0Yk9fJwYq0hmHA=";
      };
    }
    .${stdenv.hostPlatform.system} or (throw "blood: unsupported system ${stdenv.hostPlatform.system}");
in
if stdenv.buildPlatform != stdenv.hostPlatform then
  throw "blood: cross-compilation is not supported (build platform ${stdenv.buildPlatform.system}, host platform ${stdenv.hostPlatform.system}); Blood is only packaged for native x86_64-linux and aarch64-linux builds"
else
  stdenv.mkDerivation {
    pname = "blood";
    version = toolchain;

    src = fetchurl {
      url = "https://github.com/anomalyco/blood/releases/download/v${toolchain}/blood-${toolchain}-${host.name}.tar.gz";
      inherit (host) hash;
    };

    sourceRoot = ".";
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/toolchain $out/bin
      cp -a . $out/toolchain/
      # The compiler is published as a prebuilt binary; its dynamic library only accepts the
      # loader it was built against (not Nix's patched one), so proot puts glibc's loader where
      # the binary looks for it. Same pattern as bloodshell's packaging/package.nix.
      cat > $out/bin/blood << EOF
      #!${stdenv.shell}
      exec ${proot}/bin/proot -b ${stdenv.cc.libc}/lib:${host.loader} $out/toolchain/blood "\$@"
      EOF
      chmod +x $out/bin/blood
      runHook postInstall
    '';

    meta = {
      description = "The Blood programming language compiler";
      homepage = "https://github.com/anomalyco/blood";
      license = lib.licenses.mit;
      mainProgram = "blood";
      platforms = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    };
  }
