{
  pkgs,
  blood,
}:

let
  mpvLib = pkgs.lib.getLib pkgs.mpv;
in
pkgs.mkShell {
  name = "blood-mp";

  packages = [
    blood
    pkgs.clang
    pkgs.lld
    pkgs.mpv
    pkgs.git
    pkgs.python3
    pkgs.ffmpeg
    pkgs.pkg-config
    pkgs.cacert
  ];

  BLOOD_CC = "${pkgs.clang}/bin/clang";
  BLOOD_CPU = "generic";

  shellHook = ''
    export LIBRARY_PATH="${mpvLib}/lib''${LIBRARY_PATH:+:$LIBRARY_PATH}"
    export LD_LIBRARY_PATH="${mpvLib}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    echo "blood-mp dev shell: $(blood --version 2>/dev/null || echo blood)"
    echo "  blood check && blood lint && blood test"
    echo "  blood build -o build/blood-mp && ./build/blood-mp"
  '';
}
