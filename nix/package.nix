{
  lib,
  stdenv,
  callPackage,
  autoPatchelfHook,
  clang,
  lld,
  desktop-file-utils,
  mpv-unwrapped,
}:

let
  blood = callPackage ./blood.nix { };

  version = builtins.head (
    builtins.match ''.*version: "([^"]+)".*'' (builtins.readFile ../package.blood)
  );

  # `mpv-unwrapped` provides libmpv.so.2 in its `out` output (there is no separate `lib`
  # output). Avoid the `mpv` wrapper (`mpv-with-scripts`), which adds yt-dlp, Deno and the
  # ffmpeg-headless CLI (~250 MiB) to the runtime closure. No headers are needed:
  # src/mpv.blood declares the C ABI directly and package.blood links `-lmpv`.
  mpvLib = lib.getLib mpv-unwrapped;

  clangWithMpvRpath = callPackage ./cc-wrapper.nix {
    inherit clang mpvLib;
  };
in
stdenv.mkDerivation {
  pname = "blood-mp";
  inherit version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../src
      ../packaging
      ../package.blood
      ../workspace.blood
      ../blood-lint.json
      ../LICENSE
      ../README.md
      ../docs
    ];
  };

  nativeBuildInputs = [
    blood
    clang
    lld
    autoPatchelfHook
    desktop-file-utils
  ];

  buildInputs = [ mpvLib ];

  # autoPatchelfHook finds libmpv.so.2 in buildInputs and records the runtime dependency.
  runtimeDependencies = [ mpvLib ];

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    export BLOOD_CPU=generic
    export BLOOD_CC=${clangWithMpvRpath}/bin/blood-mp-clang
    export LIBRARY_PATH=${mpvLib}/lib''${LIBRARY_PATH:+:$LIBRARY_PATH}
    mkdir -p build
    blood check
    blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp
    runHook postBuild
  '';

  doCheck = true;

  checkPhase = ''
    runHook preCheck
    export HOME=$TMPDIR
    export BLOOD_CPU=generic
    export BLOOD_CC=${clangWithMpvRpath}/bin/blood-mp-clang
    export LIBRARY_PATH=${mpvLib}/lib''${LIBRARY_PATH:+:$LIBRARY_PATH}
    blood lint
    blood test
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 build/blood-mp $out/bin/blood-mp
    install -Dm644 packaging/blood-mp.desktop $out/share/applications/blood-mp.desktop
    install -Dm644 packaging/blood-mp.svg $out/share/icons/hicolor/scalable/apps/blood-mp.svg
    desktop-file-validate $out/share/applications/blood-mp.desktop
    runHook postInstall
  '';

  meta = {
    description = "A fast, native libmpv-based media player for Linux/Wayland, written in Blood";
    homepage = "https://github.com/abeb021/blood-mp";
    license = lib.licenses.mit;
    mainProgram = "blood-mp";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
