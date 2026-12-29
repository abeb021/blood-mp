# Building and developing blood-mp

`blood-mp` builds from pure Blood plus a direct libmpv FFI:

- **Blood 0.0.26** (pinned in `workspace.blood`; do not float `main`)
- **Clang + LLD ≥ 16** (Blood's C compiler toolchain; `BLOOD_CC` points at clang)
- **libmpv** at link time (`-lmpv`) and `libmpv.so.2` at runtime
- **No C bridge, no C headers, no external Blood dependencies.** `src/mpv.blood` declares the
  libmpv C ABI directly and `package.blood` lists the exact symbols; only the shared library is
  needed to link/run.

There are two supported setups: the Nix flake (recommended; exact pinned toolchain and libmpv)
and a local distro toolchain.

## Nix (flake)

The flake provides the package, a dev shell, NixOS and Home Manager modules, and a formatter
for `x86_64-linux` and `aarch64-linux`:

```sh
# Development shell: Blood 0.0.26, clang, lld, libmpv, ffmpeg, git, python3
nix develop

# Inside the shell
blood check
blood lint
blood test
blood build -o build/blood-mp
./build/blood-mp

# Or from any shell: enter the dev shell for the toolchain only, then build/run
scripts/dev build
scripts/dev run film.mkv
```

Outside the shell:

```sh
nix build            # result/bin/blood-mp (RPATH to libmpv.so.2) + desktop entry and icon
./result/bin/blood-mp
nix run              # build and run directly
nix fmt              # format all Nix files (wrapper defaults to '.')
nix fmt -- --check flake.nix nix/*.nix   # formatter check (nixfmt)
nix flake check      # evaluate outputs/checks (packages, devShells, modules where defined)
```

How the flake works:

- `nix/blood.nix` downloads the official Blood release tarball for the version in
  `workspace.blood` and verifies its SHA-256. The compiler is a prebuilt binary that requires its
  original glibc loader, so the `blood` wrapper runs it through `proot` with the Nix glibc loader
  bound at `/lib64` (`/lib` on aarch64), the same pattern as
  [`bloodshell`](https://github.com/NachoOsella/bloodshell).
- `nix/devshell.nix` sets `BLOOD_CC` to a wrapper around Nix's clang. On link steps the wrapper
  appends `-Wl,-rpath,<libmpv>/lib` (compile-only invocations and `--version`/`--help` calls pass
  through untouched). Blood's native test runner clears `LD_LIBRARY_PATH`, so this RPATH is what
  lets test binaries and `blood build` output find `libmpv.so.2` both inside and outside the dev
  shell. The shell also adds libmpv's `lib/` to `LIBRARY_PATH` (link time) and `LD_LIBRARY_PATH`
  (runtime), and puts `clang`, `ld.lld`, `ffmpeg`, `python3` and `git` on `PATH`.
- `nix/package.nix` builds from a `lib.fileset` source containing `src/`, `packaging/`,
  `package.blood`, `workspace.blood`, `blood-lint.json`, `LICENSE`, `README.md` and `docs/`.
  It runs `blood check`, `blood build -o build/blood-mp`, and in `checkPhase` runs `blood lint`
  and `blood test` headlessly through the same RPATH-injecting clang wrapper (`nix/cc-wrapper.nix`),
  so a broken test/lint fails `nix build`. It installs `$out/bin/blood-mp`, the desktop entry
  (`$out/share/applications/blood-mp.desktop`) and scalable icon
  (`$out/share/icons/hicolor/scalable/apps/blood-mp.svg`), validates the desktop file with
  `desktop-file-validate`, and uses `autoPatchelfHook` + `runtimeDependencies` so
  `libmpv.so.2` resolves from the Nix store without `LD_LIBRARY_PATH`. The package and dev shell
  link `mpv-unwrapped` (libmpv only; no yt-dlp/script wrapper), giving a runtime closure of about
  **717 MiB** instead of ~964 MiB. Package builds are native-only (cross-compilation is
  rejected); `meta.platforms` lists x86_64-linux and aarch64-linux.
- `nix/nixos.nix` and `nix/home-manager.nix` implement the modules below.
- `nix flake check` evaluates the flake outputs and defined checks. `homeManagerModules` is a
  Home Manager convention rather than a standard Nix flake output, so Nix prints a warning for it
  (not a failure); the flake/CI may evaluate the Home Manager module separately. `nix flake check`
  does not replace a clean `nix build`.

### NixOS module

Exported as `nixosModules.default` (and `nixosModules.blood-mp`):

```nix
{
  inputs.blood-mp.url = "github:abeb021/blood-mp";

  outputs = { self, nixpkgs, blood-mp, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        blood-mp.nixosModules.default
        {
          programs.blood-mp.enable = true;
          # programs.blood-mp.package = blood-mp.packages.x86_64-linux.default;
          # programs.blood-mp.defaultForVideo = false; # NixOS default: true
        }
      ];
    };
  };
}
```

The module adds the package to `environment.systemPackages`. Its `defaultForVideo` option
defaults to `true` for the NixOS module (unlike Home Manager): set
`programs.blood-mp.defaultForVideo = false` to install only the package. When enabled it
registers blood-mp as a default handler for the common video MIME types (`video/mp4`,
`video/x-matroska`, `video/webm`, `video/ogg`, `video/quicktime`, and others) through
`xdg.mime.defaultApplications`. Associations are set with `lib.mkDefault` so another declarative
module choice can override them, and they take effect when XDG MIME management is enabled
(`xdg.mime.enable`, the NixOS default); evaluation fails if `defaultForVideo = true` while
`xdg.mime.enable = false` (set `defaultForVideo = false` or enable `xdg.mime`).

### Home Manager module

Exported as `homeManagerModules.default` (and `homeManagerModules.blood-mp`). It only uses
standard Home Manager option paths, so importing it does not require an extra Home Manager
input on this flake:

```nix
{
  imports = [ inputs.blood-mp.homeManagerModules.default ];

  programs.blood-mp.enable = true;
  # programs.blood-mp.package = ...;
  # programs.blood-mp.defaultForVideo = true; # opt-in; default false
}
```

The module adds the package to `home.packages`. Video MIME associations are **opt-in**:
`defaultForVideo` defaults to `false`, so the module does not silently enable `xdg.mimeApps`
or touch `~/.config/mimeapps.list`.

When you opt in with `programs.blood-mp.defaultForVideo = true` (`xdg.mimeApps.enable = true`
is required; evaluation fails otherwise), the module configures
`xdg.mimeApps.defaultApplications` for the 13 common video MIME types (audio types are in the
desktop entry but not in the module's default set) and Home Manager owns the generated
`xdg.mimeApps` `mimeapps.list`. It does **not** merge an existing unmanaged
`~/.config/mimeapps.list`: Home Manager replaces the managed file and backs up an existing file
as `~/.config/mimeapps.list.hm-bak` on activation. To keep other associations, declare them
under `xdg.mimeApps` as well, or leave `defaultForVideo = false` and manage associations
yourself.

For local development, point the module at a built checkout once:

```nix
programs.blood-mp = {
  enable = true;
  devBinary = "/home/you/src/blood-mp/build/blood-mp"; # absolute path
};
```

That installs a `blood-mp-dev` **command** that execs the checkout binary directly (it does not
install a desktop entry). After the next `home-manager switch`, rebuild code with
`scripts/dev build` and run `blood-mp-dev` (or `scripts/dev run`) without switching Home Manager
again.

### Fast development loop (NixOS without reinstalling)

`scripts/dev` wraps the build with the flake dev shell when needed, but never builds the Nix
package or touches the system profile:

```sh
scripts/dev build            # blood check + blood build -o build/blood-mp
scripts/dev test             # blood check + blood lint + blood test (139 tests)
scripts/dev run film.mkv     # build and run build/blood-mp with arguments
scripts/dev install-desktop  # user-level blood-mp-dev.desktop + icon pointing at build/blood-mp
scripts/dev uninstall-desktop
```

`install-desktop` respects `XDG_DATA_HOME` (default `$HOME/.local/share`), writes a user-level
desktop entry named **`blood-mp-dev.desktop`** (so it does not shadow the packaged
`blood-mp.desktop` in application launchers) and installs `blood-mp.svg` under the user hicolor
icon theme. `Exec` and `TryExec` point at the checkout's `build/blood-mp`, are quoted so checkout
paths containing spaces work, and stay valid across `scripts/dev build` runs. Re-run it only if
the checkout path moves or the desktop file template changes. `uninstall-desktop` removes the
dev desktop entry and icon. Note that MIME defaults still refer to the packaged `blood-mp.desktop`
ID; the dev entry is for launching by name, not for replacing packaged MIME associations.

Alternatively stay in `nix develop` once and run `blood check`, `blood build -o build/blood-mp`
and `./build/blood-mp` directly. Nix rebuilds are only needed when `flake.nix`/`nix/*` change, not
after editing `src/*.blood`.

### Desktop entry, icon and MIME associations

`packaging/blood-mp.desktop` installs as `share/applications/blood-mp.desktop` with
`Exec=blood-mp %U`, `StartupWMClass=blood-mp`, `Icon=blood-mp`, and video/audio MIME types.
`packaging/blood-mp.svg` installs as a scalable icon under
`share/icons/hicolor/scalable/apps/blood-mp.svg`. The packaged desktop ID is
`blood-mp.desktop`, which is what the modules use for `xdg.mime.defaultApplications` /
`xdg.mimeApps.defaultApplications`. A system or Home Manager profile with the package installed
can launch it from application launchers and "Open With" menus; the desktop entry's `TryExec`
and `Exec` name is `blood-mp`. The modules' `defaultForVideo` option (opt-in on Home Manager,
on by default for the NixOS module) covers the 13 common video types only; the desktop entry
also lists common audio types for the "Open With" menu.

## Local toolchain (without Nix)

### 1. Install Blood 0.0.26

Download the release tarball for your architecture from
[`anomalyco/blood` releases](https://github.com/anomalyco/blood/releases/tag/v0.0.26)
(`blood-0.0.26-linux-x86_64.tar.gz` or `blood-0.0.26-linux-arm64.tar.gz`), extract it, and put
the `blood` binary on `PATH`:

```sh
mkdir -p "$HOME/.local/share/blood-0.0.26" "$HOME/.local/bin"
tar -xzf blood-0.0.26-linux-x86_64.tar.gz -C "$HOME/.local/share/blood-0.0.26"
ln -sf "$HOME/.local/share/blood-0.0.26/blood" "$HOME/.local/bin/blood"
blood --version   # blood 0.0.26 (...)
```

The `blood` binary expects the standard glibc loader at `/lib64/ld-linux-x86-64.so.2` (on
non-Nix distros this is already present; on NixOS use `nix develop` or the `nix/blood.nix`
wrapper).

### 2. Install compiler and libmpv

Blood shells out to clang/lld, and the app links `-lmpv`:

- **Ubuntu/Debian:**

  ```sh
  sudo apt-get install -y clang lld libmpv-dev ffmpeg git python3
  ```

  `libmpv-dev` provides `/usr/lib/x86_64-linux-gnu/libmpv.so` (link) and the runtime
  `libmpv.so.2`; `/usr/lib/x86_64-linux-gnu` is in the default loader path. If you only have
  `libmpv2`/`mpv` and no `-dev` package, `-lmpv` needs a `libmpv.so` symlink or use the Nix
  devShell.

- **Arch Linux:**

  ```sh
  sudo pacman -S clang lld mpv ffmpeg git python3
  ```

  `mpv` provides `libmpv.so` and `libmpv.so.2` under `/usr/lib`.

- **Fedora:**

  ```sh
  sudo dnf install clang lld mpv-libs-devel ffmpeg git python3
  ```

- **NixOS:** use `nix develop` (or `nix shell` with the flake's devShell); the system profile's
  `mpv` only provides the runtime library, not the linker-facing `libmpv.so`.

### 3. Check, test and build

```sh
export BLOOD_CC=$(command -v clang)
# Only needed when libmpv.so is not in a default linker directory (e.g. NixOS or /usr/local):
# export LIBRARY_PATH=/usr/lib/x86_64-linux-gnu

blood check
blood lint
blood test
mkdir -p build
blood build -o build/blood-mp
./build/blood-mp
```

`blood build` links with `-lmpv` (from `package.blood`'s `Link { libs: ["mpv"] }`), so the linker
must find `libmpv.so` via its default search path or `LIBRARY_PATH`. At runtime the binary needs
`libmpv.so.2`; if the loader cannot find it:

```sh
LD_LIBRARY_PATH=/usr/lib/x86_64-linux-gnu ./build/blood-mp
```

Headless checks and CI should avoid opening a GUI window in a live Wayland session. The binary is
the full player: `--help` and `--version` are headless-safe, and playback tests can force
`vo=null`/`ao=null` with generated media, for example:

```sh
timeout 20 ./build/blood-mp --no-config --vo=null --ao=null 'av://lavfi:sine=duration=0.2'
```

Running with no arguments opens an idle window (`force-window=yes`); use a nested/headless
compositor or `vo=null`/`ao=null` for automated checks.

## CI

`.github/workflows/ci.yml` runs on pull requests, pushes to `main`, and manual dispatch:

- **Linux job (`ubuntu-24.04`, x86_64):**
  1. Installs `clang`, `lld`, `libmpv-dev` (libmpv 0.37) and `ffmpeg`.
  2. `anomalyco/blood/.github/actions/setup-blood@v0.0.26` installs Blood 0.0.26 (matching
     `workspace.blood`).
  3. Runs `blood check`, `blood lint`, `blood test` (all tests required; test discovery
     failures fail CI), and `blood build -o build/blood-mp`.
  4. Runs headless smoke/CLI checks (e.g. `--version`, bad option exit 2, missing file exit 1,
     broken config exit 2, generated `av://lavfi` playback with `vo=null`/`ao=null`), validates
     the desktop entry and runs `shellcheck scripts/dev` (plus a temp-`XDG_DATA_HOME` check of
     `scripts/dev install-desktop` where supported).
- **Nix job (`ubuntu-24.04`):** installs Nix (flakes enabled) and runs
  `nix flake check --all-systems`, `nix fmt -- --check flake.nix nix/*.nix`,
  `nix build .#default --no-link` + `nix path-info -Sh`, then a clean-environment `--version`
  and headless lavfi smoke run on the built binary. Actions are pinned to commit SHAs.

CI runs on x86_64-linux; aarch64-linux is supported by the flake/package definition but is not
built by a dedicated CI runner here. Local Nix verification remains `nix build` /
`nix flake check`.

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `cannot find -lmpv` | `libmpv.so` is not on the linker path. Install `libmpv-dev`/`mpv-libs-devel` or set `LIBRARY_PATH` to the directory containing `libmpv.so` (in `nix develop` this is done for you). |
| `error while loading shared libraries: libmpv.so.2` | Runtime library is not in the loader path. Use the Nix package (RPATH via `autoPatchelfHook`), enter `nix develop` (its `BLOOD_CC` wrapper adds an RPATH on link), or set `LD_LIBRARY_PATH` to the directory containing `libmpv.so.2`. |
| `blood test` fails with `libmpv.so.2: cannot open shared object file` | The native test runner sanitizes `LD_LIBRARY_PATH`. Re-enter `nix develop` so `BLOOD_CC` points at the RPATH-injecting clang wrapper (`echo $BLOOD_CC` should end in `blood-mp-clang`), or ensure `libmpv.so.2` is in the default loader path. |
| `blood: 0.0.25` or another version | `workspace.blood` pins `0.0.26`; make sure the 0.0.26 `blood` is first on `PATH` and matches `blood --version`. |
| Blood compiler fails to start on NixOS | The prebuilt compiler needs the glibc loader it was built with; use the flake devShell / `nix/blood.nix` proot wrapper rather than running the tarball binary directly. |
| Launcher still shows the packaged entry / dev entry missing | `scripts/dev install-desktop` installs `blood-mp-dev.desktop` (not `blood-mp.desktop`); check `$XDG_DATA_HOME/applications` (default `~/.local/share/applications`) and re-run after moving the checkout. |
| Existing file associations disappeared after enabling Home Manager module | `defaultForVideo = true` makes Home Manager own `mimeapps.list`; an unmanaged previous file is at `~/.config/mimeapps.list.hm-bak`. Restore it or declare the associations under `xdg.mimeApps`. |
| `mpv.conf` warning / CLI option ignored | blood-mp validates `mpv.conf` and ignores unsafe files; profiles/sections are ignored. Known CLI options override `mpv.conf`. |
| `input.conf` has no effect | `input.conf` is intentionally not loaded; blood-mp uses its own input sections. |
