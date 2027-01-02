# Building and developing blood-mp

`blood-mp` builds from pure Blood plus a direct libmpv FFI. The playback engine is
**mpv/libmpv + FFmpeg + libass**:

- **Blood 0.0.26** (pinned in `workspace.blood`; do not float `main`)
- **Clang + LLD ≥ 16** (Blood's C compiler toolchain; `BLOOD_CC` points at clang)
- **libmpv** at link time and runtime: `libmpv.so.2` on Linux (0.37+ / client API 2.x),
  Homebrew `mpv`/`libmpv` on macOS (`/opt/homebrew/lib`), and `libmpv-2.dll` with an import
  library (`vendor/mpv/mpv.lib`) on Windows
- **No C bridge, no C headers, no external Blood dependencies.** `src/mpv.blood` declares the
  libmpv C ABI directly and `package.blood` lists the exact symbols; only the shared library is
  needed to link/run.

Setup paths: the Nix flake on Linux (recommended; exact pinned toolchain and libmpv), a local
Linux toolchain, or native macOS arm64 / Windows x86_64 builds with the official Blood release.

## Nix (flake)

The flake provides the package, a dev shell, NixOS and Home Manager modules, and a formatter
for `x86_64-linux` and `aarch64-linux`:

```sh
# Development shell: Blood 0.0.26, clang, lld, libmpv, ffmpeg, git, python3
nix develop

# Inside the shell
blood check
blood lint
blood test             # 301 tests
scripts/dev build     # optimized release build -> build/blood-mp
./build/blood-mp

# Or from any shell: enter the dev shell for the toolchain only, then build/run
scripts/dev build
scripts/dev test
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
  `buildPhase` runs `blood check` and the optimized `blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp`; `checkPhase` runs
  `blood lint` and `blood test` (301 tests) headlessly through the same RPATH-injecting clang
  wrapper (`nix/cc-wrapper.nix`), so a broken test/lint fails `nix build`. It installs
  `$out/bin/blood-mp`, the desktop entry (`$out/share/applications/blood-mp.desktop`) and
  scalable icon (`$out/share/icons/hicolor/scalable/apps/blood-mp.svg`), validates the desktop
  file with `desktop-file-validate`, and uses `autoPatchelfHook` + `runtimeDependencies` so
  `libmpv.so.2` resolves from the Nix store without `LD_LIBRARY_PATH`. The package and dev shell
  link `mpv-unwrapped` (libmpv only; no yt-dlp/script wrapper), giving a runtime closure of about
  **717 MiB** instead of ~964 MiB. Package builds are native-only (cross-compilation is
  rejected); `meta.platforms` lists x86_64-linux and aarch64-linux. The Nix job in CI builds with
  the flake-pinned nixpkgs (mpv 0.42); x86_64-linux is the CI-verified platform.
- `nix/nixos.nix` and `nix/home-manager.nix` implement the modules below.
- `nix flake check` evaluates the flake outputs and defined checks, including a lightweight
  module evaluation check (`checks.<system>.module-eval`) for `defaultForVideo` installation,
  `lib.mkDefault` overrides, `xdg.mimeApps` assertions and `devBinary`. `homeManagerModules` is a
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
          # programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";
        }
      ];
    };
  };
}
```

The module adds the package (or the `devBinary` wrapper when configured) to
`environment.systemPackages`. Its `defaultForVideo` option defaults to `true` for the NixOS
module (unlike Home Manager): set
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
  # programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";
}
```

The module adds the package to `home.packages`. Video MIME associations are **opt-in**:
`defaultForVideo` defaults to `false`, so the module does not silently enable `xdg.mimeApps`
or touch `~/.config/mimeapps.list`.

When you opt in with `programs.blood-mp.defaultForVideo = true` (`xdg.mimeApps.enable = true`
is required; evaluation fails otherwise), the module registers the 13 common video MIME types
(audio types are in the desktop entry but not in the module's default set) in both
`xdg.mimeApps.defaultApplications` and `xdg.mimeApps.associations.added`. Both are set with
`lib.mkDefault`, so an explicit `xdg.mimeApps` choice for a MIME type wins; Home Manager owns
the generated `mimeapps.list`. It does **not** merge an existing unmanaged
`~/.config/mimeapps.list`: Home Manager replaces the managed file and backs up an existing file
as `~/.config/mimeapps.list.hm-bak` on activation. To keep other associations, declare them
under `xdg.mimeApps` as well, or leave `defaultForVideo = false` and manage associations
yourself.

For local development, point the module at a built checkout once (both Home Manager and NixOS
modules support this option):

```nix
programs.blood-mp = {
  enable = true;
  devBinary = "/home/you/src/blood-mp/build/blood-mp"; # absolute path
};
```

When `devBinary` is set, `nix/dev-package.nix` builds a drop-in wrapper package instead of
installing `cfg.package`. It keeps the normal `blood-mp` command and `blood-mp.desktop` ID
(launchers, file associations and MIME handlers), but the wrapper execs the checkout binary
directly; `blood-mp-dev` remains available as an alias. After the next Home Manager/NixOS switch,
rebuild code with `scripts/dev build`; the next launch of `blood-mp`, the desktop launcher or a
media file uses the new binary without another switch. The wrapper does not copy the binary, so
the configured path must exist when the player is launched.

### Fast development loop (NixOS without reinstalling)

`scripts/dev` wraps the build with the flake dev shell when needed, but never builds the Nix
package or touches the system profile:

```sh
scripts/dev build            # blood check + optimized release build -> build/blood-mp
scripts/dev test             # blood check + blood lint + blood test (301 tests)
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
dev desktop entry and icon. This standalone helper is for non-Nix systems; its separate ID keeps
MIME defaults on the packaged `blood-mp.desktop`. On NixOS/Home Manager use `devBinary` instead,
which replaces the normal `blood-mp.desktop` entry as well.

Alternatively stay in `nix develop` once and run `blood check`, `scripts/dev build`
(`--release --opt=z --lto=full --strip-blame`; falls back to `--opt=z --strip-blame` without
LTO when `BLOOD_CC` is not Clang-named) and `./build/blood-mp` directly. Nix rebuilds are only needed when `flake.nix`/`nix/*` change, not
after editing `src/*.blood`.

### Desktop entry, icon and MIME associations

`packaging/blood-mp.desktop` installs as `share/applications/blood-mp.desktop` with
`Exec=blood-mp %U`, `Comment=Play video and audio with libmpv`, `StartupWMClass=blood-mp`,
`Icon=blood-mp`, and video/audio MIME types. `packaging/blood-mp.svg` installs as a scalable
icon under `share/icons/hicolor/scalable/apps/blood-mp.svg`. `packaging/AppRun` is the AppImage
entrypoint (sets `LD_LIBRARY_PATH` to the bundled `usr/lib` and execs `usr/bin/blood-mp`). The
packaged desktop ID is `blood-mp.desktop`, which is what the modules use for
`xdg.mime.defaultApplications` / `xdg.mimeApps.defaultApplications` (and
`xdg.mimeApps.associations.added` on Home Manager) and what the MPRIS `DesktopEntry` property
reports. A system or Home Manager profile with the package installed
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
  devShell. Ubuntu 24.04 ships libmpv 0.37 (the CI floor).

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
blood test             # 301 tests
scripts/dev build     # or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp
./build/blood-mp
```

`scripts/dev build` produces the ~0.68 MB `-Oz` LTO release binary with blame stripped
(`--release --opt=z --lto=full --strip-blame`); plain `blood build` still works for debugging
but produces the larger unstripped-blame binary (~1.3 MB) and will exceed the 800 KiB size
budget. `blood build` links with `-lmpv` (from `package.blood`'s `Link { libs: ["mpv"] }`), so the linker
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

## macOS and Windows native builds

The pinned Blood 0.0.26 toolchain has official macOS arm64 and Windows x86_64 release builds.
`package.blood` selects the platform link settings automatically:

- **macOS arm64 (macOS 15 or newer):** `macos: Link` links `-lmpv` with `-L/opt/homebrew/lib`
  and an `/opt/homebrew/lib` rpath. Install Xcode Command Line Tools, Homebrew `mpv` and the
  Blood 0.0.26 `macos-arm64` archive, then:

  ```sh
  brew install mpv
  blood check
  blood lint
  blood test
  blood build -o build/blood-mp
  ./build/blood-mp --version
  ./build/blood-mp --no-config --vo=null --ao=null 'av://lavfi:sine=duration:0.2'
  scripts/release-macos.sh --binary build/blood-mp --version 0.2.0 --out dist
  ```

  The resulting `blood-mp-<version>-macos-arm64.tar.gz` contains `bin/blood-mp` and docs; users
  still need `brew install mpv`. Config and resume positions live in
  `~/Library/Application Support/blood-mp`. The release workflow (`macos-release`) runs the
  same checks on `macos-26` (Apple silicon).

- **Windows x86_64 (Windows 10 or newer):** install LLVM (Clang + `lld-link.exe`), Visual Studio
  Build Tools with the C++ desktop workload and a Windows 10/11 SDK, and extract the Blood 0.0.26
  `windows-x86_64` archive (`bin/blood.exe` and `share/blood/std-store`). Get a libmpv dev
  package (for example the pinned shinchiro `mpv-dev-x86_64` archive used in CI or MSYS2
  `mingw-w64-x86_64-mpv`), then:

  ```powershell
  New-Item -ItemType Directory -Force -Path vendor\mpv, build | Out-Null
  Copy-Item libmpv-2.dll vendor\mpv\libmpv-2.dll
  # No .lib is shipped in mpv-dev; lld-link accepts the MinGW import library as mpv.lib.
  Copy-Item libmpv.dll.a vendor\mpv\mpv.lib
  Copy-Item libmpv-2.dll build\libmpv-2.dll
  $env:PATH = "$PWD\vendor\mpv;$env:PATH"
  blood check
  blood lint
  blood test
  blood build -o build/blood-mp.exe
  .\build\blood-mp.exe --version
  .\build\blood-mp.exe --no-config --vo=null --ao=null 'av://lavfi:sine=duration:0.2'
  pwsh -File scripts\release-windows.ps1 -Binary build\blood-mp.exe -Version 0.2.0 `
    -LibMpv vendor\mpv\libmpv-2.dll -OutDir dist
  ```

  Cacheable native tests run with a scrubbed `PATH` (Windows system directories only), so the
  ephemeral CI job also copies `libmpv-2.dll` to `%SystemRoot%\System32\libmpv-2.dll` before
  `blood test`; for local test runs put the DLL in a system search directory or copy it beside
  the test binary. The release zip contains `blood-mp.exe`, `libmpv-2.dll` beside it,
  `README-windows.txt`, `README.md`, `CHANGELOG.md` and `LICENSE`. Config lives in
  `%APPDATA%\blood-mp` and resume positions in `%LOCALAPPDATA%\blood-mp`; MPRIS is Linux-only.
  The release workflow (`windows-release`) runs the same checks on `windows-2025`.

## Verification and release tooling

### Tests and sanitizers

- `blood test` runs **301** colocated tests in `src/*_tests.blood`. Suites cover CLI, config, main helpers,
  controller/layout/hit-testing, ASS, themes, overlay, input decoding, player integration,
  library (paths/URLs/natural sort/folders/M3U/resume), subtitles (parsing/sidecar/search/study),
  MPRIS wire protocol/dispatch (plus a private `dbus-daemon` integration test that skips when no
  daemon is available) and direct libmpv FFI.
- ASan/UBSan sanitizer test runs pass locally on Linux where supported by the Blood toolchain;
  CI runs the normal test suite (with test discovery and pass-count checks) on Linux, Nix,
  macOS arm64 and Windows x86_64, plus release jobs. macOS/Windows path and config tests are
  platform-conditional; the MPRIS socketpair test skips on Windows.
- Nix `checkPhase` runs `blood lint` + `blood test`; CI Linux/macOS/Windows run `blood check`,
  `blood lint` and `blood test`, then build and smoke-run.

### CLI and config path checks (`scripts/cli-checks.sh`)

`scripts/cli-checks.sh [BINARY]` runs the built binary headlessly with private temp `HOME`/
`XDG_STATE_HOME`/config dirs and `--vo=null --ao=null`: an explicit `--config-dir` containing
spaces and `&` loads `config.conf` and reports parse errors with exit code 2; `--no-config`
overrides `--config-dir` and plays a short lavfi clip with exit code 0; `--config-dir=` and a
missing `--config-dir` value fail with exit code 2; the literal `--config-dir=--strange` form
is accepted; and a relative `XDG_CONFIG_HOME` falls back to the `HOME` config directory. It
takes no display or audio device and is run by Linux CI and the Linux release job.

### Headless GUI smoke (`scripts/gui-smoke.sh`)

Starts a private Xvfb display (chosen in `:90..:130`) and a nested **sway** session (X11 backend,
pixman software renderer) with temporary `XDG_RUNTIME_DIR`/`XDG_CONFIG_HOME`/`XDG_CACHE_HOME`/
`XDG_STATE_HOME`; it never touches a live desktop session. It builds nothing (uses
`build/blood-mp` by default; pass a path or set `BLOOD_MP_BIN`), runs the real binary with
`vo=wlshm`, `ao=null`, `--loop-file=inf`, `--fullscreen=yes`, drives it with `xdotool`, captures
the X root window (ImageMagick `import`/`magick` or ffmpeg x11grab) and compares frames with
`scripts/smoke/pixdiff.py`:

- window appears (`app_id=blood-mp`) and process stays alive;
- frames change while playing, freeze after click-to-pause, change again after click-to-resume;
- `Tab` changes the frame (playlist panel opens) and a second `Tab` restores it;
- `q` exits cleanly with status 0;
- audio-only lavfi input creates a window and accepts `q` (exit 0);
- CLI checks: `--version` 0, unknown option `-x` 2, missing file 1, headless lavfi playback 0.

Requirements: `Xvfb`, `sway`, `swaymsg`, `xdotool`, `python3`, and ImageMagick or ffmpeg with
x11grab. Exit codes: `0` pass, `1` assertion/playback failure, `2` missing binary/tools/config.
`SMOKE_KEEP=1` keeps the temp directory for inspection. The `gui-smoke.yml` workflow runs this
script plus `scripts/compat.sh` on Ubuntu 24.04 (libmpv 0.37, `libmpv-dev`).

### Screenshots (`scripts/screenshots.sh`)

Uses the same private Xvfb + nested sway setup to capture real UI frames into `docs/screenshots`
(or `OUT_DIR`) headlessly and assemble the animated `demo.gif` (controls visible → auto-hide →
wake on pointer motion). The committed gallery contains `main`, `playlist`, `settings`, `study`,
`tracks`, `audio`, `idle` and `demo.gif`, referenced from `README.md` and copied to `site/assets`
by the site maintainer. Options/environment: `BIN`, `OUT_DIR`, `SCREENSHOTS_KEEP=1`. Requires
`Xvfb`, `sway`, `swaymsg`, `xdotool`, `python3`, `ffmpeg` and ImageMagick. WebP is used when
ImageMagick supports it, otherwise PNG. Nothing is written outside `OUT_DIR` and a temp dir;
the live session is never touched.

### Benchmarks (`scripts/bench-video.sh`, `scripts/bench-video-wayland.sh`, `scripts/bench.sh`)

`scripts/bench-video.sh` measures real 1080p60 video playback under an isolated headless
Xvfb X11 display (startup to first frame, idle/playing PSS and RSS, CPU on one core, dropped
frames, frames per second, threads, processes) with a real H.264/AAC clip or a generated
1080p60 fixture. `scripts/bench.sh` is the original headless comparison against system `mpv`
(`--version` and `--no-config --vo=null --ao=null av://lavfi:testsrc2=duration=2`) using
direct `posix_spawn` + `wait4` measurements (median wall/CPU time, max RSS). Results,
methodology and caveats are recorded in [`BENCHMARKS.md`](BENCHMARKS.md); they are single-host
measurements, not cross-machine claims. Environment for `bench-video.sh`: `BIN`, `MPV_BIN`,
`BENCH_VIDEO`, `BENCH_RUNS`, `BENCH_PLAY_SECONDS`, `BENCH_IDLE_SECONDS`, `BENCH_HWDEC`,
plus optional guardrails `BENCH_MAX_STARTUP_MS`, `BENCH_MAX_IDLE_PSS_MB`,
`BENCH_MAX_PLAY_PSS_MB` and `BENCH_MAX_PLAY_CPU` (unset by default; the table is printed before
the exit check; requires `python3`, `Xvfb`, and `ffmpeg`/`ffprobe` for the default fixture).

`scripts/bench-video-wayland.sh` measures the same real-video metrics on the Linux Wayland/GPU
path inside an isolated headless Weston session (`--backend=headless --renderer=gl`,
1920×1080@60) with `gpu-next` and direct VAAPI decode; no Xvfb/X11 is used. Environment for
`bench-video-wayland.sh`: `BIN`, `MPV_BIN`, `BENCH_WESTON` (default `weston` on `PATH`; e.g.
`nix shell nixpkgs#weston --command scripts/bench-video-wayland.sh` or
`nix build nixpkgs#weston && BENCH_WESTON=$PWD/result/bin/weston ...`), `BENCH_VIDEO`,
`BENCH_RUNS`, `BENCH_PLAY_SECONDS`, `BENCH_IDLE_SECONDS`, `BENCH_HWDEC`, `BENCH_WL_VO`,
`BENCH_WL_EXTRA`, plus the same optional guardrails `BENCH_MAX_STARTUP_MS`,
`BENCH_MAX_IDLE_PSS_MB`, `BENCH_MAX_PLAY_PSS_MB` and `BENCH_MAX_PLAY_CPU` (unset by default;
the table is printed before the exit check). Requires `python3`, Linux `/proc`, Weston with
headless GL support, and `ffmpeg`/`ffprobe` for the default fixture; Weston and temp dirs are
always cleaned up. Environment for `bench.sh`: `BIN`, `MPV_BIN`, `BENCH_STARTUP_RUNS`,
`BENCH_PLAYBACK_RUNS`, `BENCH_DURATION` (requires `python3`).

### Binary size guardrail (`scripts/check-size.sh`)

`scripts/check-size.sh [BINARY]` prints the built binary size against the default 800 KiB
budget (`BLOOD_MP_MAX_BYTES` or `--max-bytes` overrides it), plus a largest-first ELF section
breakdown when binutils `size -A` is available. It exits 1 when over budget and is run in Linux
CI and the Linux release job on `build/blood-mp`. Baseline and current section shares are
recorded in [`BENCHMARKS.md`](BENCHMARKS.md#regression-guardrails).

### Compatibility matrix (`scripts/compat.sh`)

Synthesizes small fixtures from ffmpeg `lavfi` sources in a temp directory (MP4 H.264/AAC, MKV,
WebM, WAV, FLAC, MP3, plus virtual lavfi inputs) and runs the real binary with `--no-config
--vo=null --ao=null`, printing markdown tables (spec, size, SHA-256, exit code, PASS/skip) and
input handling checks (missing file 1, unknown option 2, missing-then-valid playlist 0, two-file
playlist 0, repeated `--audio-file` 0). Missing encoders become `skipped` rows. Fixtures are
never committed. Environment: `BIN` (or first arg), `FFMPEG_BIN`, `COMPAT_TIMEOUT` (default 20 s),
`COMPAT_KEEP=1`. Results and untested areas are documented in
[`COMPATIBILITY.md`](COMPATIBILITY.md).

### Release artifacts and `install.sh`

```sh
blood build -o build/blood-mp
scripts/release --binary build/blood-mp --version 0.2.0 --out dist --require-appimage   # Linux
scripts/release-macos.sh --binary build/blood-mp --version 0.2.0 --out dist            # macOS arm64
# Windows (PowerShell):
pwsh -File scripts/release-windows.ps1 -Binary build/blood-mp.exe -Version 0.2.0 `
  -LibMpv libmpv-2.dll -OutDir dist
```

`scripts/release` builds (Linux x86_64 only):

- `blood-mp-<version>-x86_64-linux.tar.gz` — contains `blood-mp-<version>/bin/blood-mp`,
  `share/applications/blood-mp.desktop`, `share/icons/hicolor/scalable/apps/blood-mp.svg` and
  `share/doc/blood-mp/{LICENSE,README.md,CHANGELOG.md}`. Deterministic tar entries (sorted,
  numeric owner, `SOURCE_DATE_EPOCH` if set). **Requires system `libmpv.so.2` (0.37+) at
  runtime.**
- `blood-mp-<version>-x86_64.AppImage` — uses `packaging/AppRun`; recursively bundles the
  binary's non-glibc shared libraries (including libmpv, FFmpeg libraries, libass, libplacebo,
  etc.) via `ldd` into `usr/lib`, leaving glibc and core system libraries to the host. Downloads
  `appimagetool` into `~/.cache/blood-mp-release` (or `BLOOD_MP_RELEASE_CACHE`) if not found;
  override with `--appimagetool`/`APPIMAGETOOL`/`BLOOD_MP_APPIMAGETOOL`. Use `--no-appimage` to
  build only the tarball, `--require-appimage` to fail instead of skipping when AppImage tooling
  is unavailable.
- `SHA256SUMS` — checksums for the produced Linux artifacts (the release publish job builds
  one combined `SHA256SUMS` covering all platforms).

The Linux release job also runs `scripts/check-size.sh build/blood-mp` before packaging, so an
over-budget binary fails the release rather than shipping. `scripts/release-macos.sh` builds
`blood-mp-<version>-macos-arm64.tar.gz` with
`blood-mp-<version>/bin/blood-mp`, `README-macos.txt` and `share/doc/blood-mp/{LICENSE,README.md,CHANGELOG.md}`.
`scripts/release-windows.ps1` builds `blood-mp-<version>-windows-x86_64.zip` with
`blood-mp-<version>/blood-mp.exe`, `libmpv-2.dll`, `README-windows.txt`, `LICENSE`,
`README.md` and `CHANGELOG.md`.

`install.sh` installs the Linux tarball release (not the AppImage or macOS/Windows archives):
downloads
`blood-mp-<version>-x86_64-linux.tar.gz` and `SHA256SUMS` from GitHub Releases (or
`BLOOD_MP_BASE_URL`/`BLOOD_MP_RELEASE_URL`), verifies SHA-256, extracts, and installs
`$prefix/bin/blood-mp`, desktop entry (with `Exec`/`TryExec` rewritten to the installed path),
icon and docs under `$prefix/share/doc/blood-mp`. Defaults: `--version 0.2.0`, `--prefix
$HOME/.local`; `XDG_DATA_HOME` (default `$HOME/.local/share`) for desktop/icon. Options:
`--version`, `--prefix`, `--local-tarball`/`--file` with `--local-sha256sums`, `--uninstall`,
`-h`/`--help`. It warns if neither `sha256sum` nor `shasum` is available (checksum verification
skipped) and reminds users that the tarball needs system `libmpv.so.2` and that the AppImage is
self-contained.

The `release.yml` workflow is triggered by pushing a `v*` tag (or manual `workflow_dispatch`,
which is a dry run and does not create a GitHub release). A `prepare` job resolves the version
from `package.blood` and the tag/input and requires a matching `CHANGELOG.md` `## [<version>]`
section. Three parallel jobs build and test the Linux x86_64 (tarball + AppImage, validates
scripts/desktop entry/AppRun, install/uninstall via `install.sh`, AppImage tests), macOS arm64
(tarball; `otool` libmpv check, extraction smoke) and Windows x86_64 (zip with bundled
`libmpv-2.dll`; extraction smoke) artifacts. On a tag push, the `publish` job downloads all
three artifact sets, verifies and combines them into one `SHA256SUMS`, extracts release notes
from `CHANGELOG.md` and creates the GitHub release. Manual runs upload workflow artifacts from
each platform without publishing.

### CI and workflows (`.github/workflows/`)

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `ci.yml` | PRs, pushes to `main`, manual | **Linux (ubuntu-24.04, x86_64):** clang/lld/libmpv-dev (libmpv 0.37)/ffmpeg/pkg-config/desktop-file-utils/shellcheck, Blood 0.0.26; check, lint, test (with picked/passed count guard), build, binary size budget (`scripts/check-size.sh`), headless smoke, CLI exit codes, config path integration checks (`scripts/cli-checks.sh`), desktop validation, shellcheck, dev desktop install/uninstall test, size-guardrail pass/fail self-check. **Nix (x86_64-linux):** flake check `--all-systems`, formatter check, `nix build` (mpv 0.42) + closure size, clean-env `--version` and lavfi smoke run. Actions pinned to commit SHAs. |
| `gui-smoke.yml` | PRs, pushes to `main`, manual | Ubuntu 24.04 with libmpv 0.37, `xvfb`, `sway`, `xdotool`, ImageMagick, python3, ffmpeg, shellcheck; builds, script syntax/shellcheck/pixdiff compile check, runs `scripts/gui-smoke.sh` and `scripts/compat.sh`. |
| `release.yml` | `v*` tags (release), manual (dry run) | Version/tag/CHANGELOG check; check/lint/test/build/smoke; binary size budget (`scripts/check-size.sh`); CLI/config path checks (`scripts/cli-checks.sh`); validates scripts/desktop/AppRun; builds tarball + AppImage + SHA256SUMS; verifies checksums, `install.sh` install/uninstall and AppImage; extracts release notes; uploads artifacts; creates GitHub release on tag push. |
| `pages.yml` | pushes to `main` touching `site/**` or the workflow, manual | Uploads `site/` as a Pages artifact and deploys to GitHub Pages (no build step). |

CI runs on x86_64-linux; aarch64-linux is supported by the flake/package definition but is not
built by a dedicated CI runner here. Local Nix verification remains `nix build` /
`nix flake check`.

### Website (GitHub Pages)

The landing page lives in `site/` (`index.html`, `css/main.css`, `css/demo.css`, `js/main.js`,
`js/demo.js`, screenshots and fonts in `site/assets/`). It is static, has no build step, no
external fonts/scripts/analytics and serves `site/` as-is. The small local script provides
progressive enhancement (install tabs, copy buttons, screenshot lightbox, mobile menu); the
content remains readable with JavaScript disabled, and the interactive browser controller
recreation needs JavaScript (without it the Harbor Fog fallback video plays directly). The page
is a dark editorial design: near-black background, crimson accents, JetBrains Mono throughout,
square corners and a warm paper Engine section, all self-hosted.

One-time setup: repository **Settings → Pages → Build and deployment → Source: GitHub Actions**.
`pages.yml` then publishes `site/` to **https://abeb021.github.io/blood-mp/** on pushes to `main`
that touch `site/**` (or manual dispatch). The workflow needs `pages: write` and `id-token:
write` (already set).

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `cannot find -lmpv` | `libmpv.so` is not on the linker path. Install `libmpv-dev`/`mpv-libs-devel` or set `LIBRARY_PATH` to the directory containing `libmpv.so` (in `nix develop` this is done for you). |
| `error while loading shared libraries: libmpv.so.2` | Runtime library is not in the loader path. Use the Nix package (RPATH via `autoPatchelfHook`), enter `nix develop` (its `BLOOD_CC` wrapper adds an RPATH on link), set `LD_LIBRARY_PATH` to the directory containing `libmpv.so.2`, or use the self-contained AppImage. |
| `blood test` fails with `libmpv.so.2: cannot open shared object file` | The native test runner sanitizes `LD_LIBRARY_PATH`. Re-enter `nix develop` so `BLOOD_CC` points at the RPATH-injecting clang wrapper (`echo $BLOOD_CC` should end in `blood-mp-clang`), or ensure `libmpv.so.2` is in the default loader path. |
| `blood: 0.0.25` or another version | `workspace.blood` pins `0.0.26`; make sure the 0.0.26 `blood` is first on `PATH` and matches `blood --version`. |
| Blood compiler fails to start on NixOS | The prebuilt compiler needs the glibc loader it was built with; use the flake devShell / `nix/blood.nix` proot wrapper rather than running the tarball binary directly. |
| Launcher still shows the packaged entry / dev entry missing | On NixOS/Home Manager set `programs.blood-mp.devBinary` (replaces `blood-mp`, `blood-mp.desktop` and MIME handlers) and switch once. Without Nix, `scripts/dev install-desktop` installs the separate `blood-mp-dev.desktop` ID; check `$XDG_DATA_HOME/applications` and re-run after moving the checkout. |
| macOS tarball exits with a libmpv error | Install Homebrew mpv (`brew install mpv`); the binary links `libmpv` from `/opt/homebrew/lib`. |
| Windows build cannot find `mpv` or `libmpv-2.dll` | Put `libmpv-2.dll` and the import library copied as `mpv.lib` in `vendor/mpv/` (see above), and keep `libmpv-2.dll` beside `blood-mp.exe` at runtime. |
| Windows `blood test` fails with exit 53 / DLL not found | Cacheable native tests use a scrubbed `PATH`; copy `libmpv-2.dll` into a system search directory (CI copies it to `%SystemRoot%\System32`) or beside the test binary. |
| Existing file associations disappeared after enabling Home Manager module | `defaultForVideo = true` makes Home Manager own `mimeapps.list`; an unmanaged previous file is at `~/.config/mimeapps.list.hm-bak`. Restore it or declare the associations under `xdg.mimeApps`. |
| `mpv.conf` warning / CLI option ignored | blood-mp validates `mpv.conf` and ignores unsafe files; profiles/sections are ignored. Known CLI options override `mpv.conf`. Editing `mpv.conf` requires a restart. |
| `input.conf` has no effect | `input.conf` is intentionally not loaded; blood-mp uses its own input sections (an ignore warning is printed at startup). |
| Settings panel can't change accent/font | `ui-accent` and `ui-font` are config-file only; edit `config.conf` — live reload (~750 ms) picks it up. |
| Settings changes not saved | Check `--no-config` or an unwritable config directory; the error pill shows persistence failures. |
| MPRIS not visible to `playerctl` | Ensure a D-Bus session bus with a path socket is available (`DBUS_SESSION_BUS_ADDRESS=unix:path=...` or `$XDG_RUNTIME_DIR/bus`); abstract sockets are not supported by Blood 0.0.26. MPRIS is optional and never blocks playback. |
| Tarball exits with a libmpv error | The tarball needs a system `libmpv.so.2` 0.37+; use the AppImage (bundled libmpv) or the Nix package instead. |
| AppImage won't start (`FUSE`) | Use `--appimage-extract-and-run` or set `APPIMAGE_EXTRACT_AND_RUN=1` on systems without FUSE. |
| `scripts/gui-smoke.sh` says missing tools | Install `Xvfb`, `sway`, `xdotool`, ImageMagick (or ffmpeg with x11grab), `python3` and `ffmpeg`; see the script header. |
