{ lib, pkgs }:

# A drop-in replacement for the packaged blood-mp that runs a locally built
# binary directly. The `blood-mp` command, `blood-mp-dev` alias and
# `blood-mp.desktop` entry all keep the packaged names, so file associations
# and launchers use the checkout build after `scripts/dev build` without
# another Home Manager or NixOS switch.
{ devBinary }:

let
  version = builtins.head (
    builtins.match ''.*version: "([^"]+)".*'' (builtins.readFile ../package.blood)
  );
in
pkgs.runCommand "blood-mp-dev"
  {
    pname = "blood-mp-dev";
    inherit version;
    meta = {
      description = "Blood Media Player development wrapper for a local checkout build";
      homepage = "https://github.com/abeb021/blood-mp";
      license = lib.licenses.mit;
      mainProgram = "blood-mp";
      platforms = lib.platforms.linux;
    };
  }
  ''
    runHook preInstall

    mkdir -p $out/bin $out/share/applications $out/share/icons/hicolor/scalable/apps

    cat > $out/bin/blood-mp <<'EOF'
    #!${pkgs.runtimeShell}
    exec ${lib.escapeShellArg devBinary} "$@"
    EOF
    chmod 755 $out/bin/blood-mp
    ln -s blood-mp $out/bin/blood-mp-dev

    install -m 644 ${../packaging/blood-mp.desktop} $out/share/applications/blood-mp.desktop
    install -m 644 ${../packaging/blood-mp.svg} $out/share/icons/hicolor/scalable/apps/blood-mp.svg
    if command -v desktop-file-validate >/dev/null 2>&1; then
      desktop-file-validate $out/share/applications/blood-mp.desktop
    fi

    runHook postInstall
  ''
