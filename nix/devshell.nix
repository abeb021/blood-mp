{
  pkgs,
  blood,
}:

let
  mpvLib = pkgs.lib.getLib pkgs.mpv;

  # Blood's native test runner clears LD_LIBRARY_PATH before running test binaries, so a
  # binary linked with -lmpv cannot find libmpv.so.2 unless it carries an RPATH. BLOOD_CC is
  # the one setting Blood always uses to invoke the C compiler, so wrap clang and add the
  # mpv library directory as a RUNPATH on link steps. Test binaries and `blood build` output
  # then run both inside and outside the dev shell without LD_LIBRARY_PATH.
  clangWithMpvRpath = pkgs.writeShellScriptBin "blood-mp-clang" ''
    link=1
    input=0
    for arg in "$@"; do
      case "$arg" in
        -c|-S|-E|-M|-MM|-fsyntax-only|--version|--help)
          link=0
          ;;
        -)
          input=1
          ;;
        -*)
          ;;
        *)
          input=1
          ;;
      esac
    done
    if [ "$link" = 1 ] && [ "$input" = 1 ]; then
      exec ${pkgs.clang}/bin/clang "$@" -Wl,-rpath,${mpvLib}/lib
    else
      exec ${pkgs.clang}/bin/clang "$@"
    fi
  '';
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

  BLOOD_CC = "${clangWithMpvRpath}/bin/blood-mp-clang";
  BLOOD_CPU = "generic";

  shellHook = ''
    export LIBRARY_PATH="${mpvLib}/lib''${LIBRARY_PATH:+:$LIBRARY_PATH}"
    export LD_LIBRARY_PATH="${mpvLib}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    echo "blood-mp dev shell: $(blood --version 2>/dev/null || echo blood)"
    echo "  blood check && blood lint && blood test"
    echo "  blood build -o build/blood-mp && ./build/blood-mp"
  '';
}
