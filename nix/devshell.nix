{
  pkgs,
  blood,
}:

let
  # `mpv-unwrapped`'s `out` output provides libmpv.so.2 without the `mpv` wrapper's
  # yt-dlp/Deno/ffmpeg-headless CLI closure.
  mpvLib = pkgs.lib.getLib pkgs.mpv-unwrapped;

  # Wrap clang so link steps carry an RPATH to libmpv (see nix/cc-wrapper.nix).
  clangWithMpvRpath = pkgs.callPackage ./cc-wrapper.nix {
    clang = pkgs.clang;
    inherit mpvLib;
  };
in
pkgs.mkShell {
  name = "blood-mp";

  packages = [
    blood
    pkgs.clang
    pkgs.lld
    pkgs.mpv-unwrapped
    pkgs.git
    pkgs.python3
    pkgs.ffmpeg
    pkgs.pkg-config
    pkgs.cacert
    pkgs.nixfmt
    pkgs.shellcheck
    pkgs.desktop-file-utils
  ];

  BLOOD_CC = "${clangWithMpvRpath}/bin/blood-mp-clang";
  BLOOD_CPU = "generic";

  shellHook = ''
    export LIBRARY_PATH="${mpvLib}/lib''${LIBRARY_PATH:+:$LIBRARY_PATH}"
    export LD_LIBRARY_PATH="${mpvLib}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    echo "blood-mp dev shell: $(blood --version 2>/dev/null || echo blood)"
    echo "  blood check && blood lint && blood test"
    echo "  blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp && ./build/blood-mp"
  '';
}
