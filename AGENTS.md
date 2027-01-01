# Working on blood-mp

Blood Media Player: a fast native media player for Linux, macOS and Windows built on
**mpv/libmpv** (with **FFmpeg** codecs and **libass** subtitles) with its controller written in
Blood. Read
[`docs/RESEARCH.md`](docs/RESEARCH.md), [`docs/PLAN.md`](docs/PLAN.md) and
[`docs/SPIKE.md`](docs/SPIKE.md) before changing anything. Module details live in
[`docs/CLI.md`](docs/CLI.md), [`docs/RUNTIME.md`](docs/RUNTIME.md),
[`docs/CONTROLLER.md`](docs/CONTROLLER.md), [`docs/STUDY.md`](docs/STUDY.md),
[`docs/MPRIS.md`](docs/MPRIS.md) and [`docs/MPV_API.md`](docs/MPV_API.md).

## Current stage

**v0.2.0 released.** The v0.1 feature set (CLI/config with live reload and comment-preserving
settings persistence, direct libmpv FFI, mpv-owned window, ASS controller overlay with
settings/themes/tracks/study/open/playlist/idle/resume/compact-audio panels, subtitle study,
playlist/path/resume library, pure-Blood MPRIS 2.2 + ScreenSaver inhibit on Linux, Nix
package/modules, desktop entry/icon, release tarball/AppImage/`install.sh`/release workflow,
bench/compat/GUI-smoke/screenshot tooling and static `site/`) now also runs natively on macOS
arm64 (Homebrew mpv) and Windows x86_64 (bundled `libmpv-2.dll`). The Home Manager and NixOS
modules provide `devBinary` to run a checkout build through the normal `blood-mp` command and
desktop entry without switching. Tests: **301** colocated Blood tests; ASan/UBSan runs pass
locally on Linux; CI builds and tests Linux, Nix, macOS and Windows. Do not regress the working
player; update docs when behavior or contracts change.

## Hard constraints

- **Standalone project.** Keep blood-mp independent: do not couple docs, site or code to other
  projects, and do not name or compare competitors in tracked files. Put any prior-art notes in
  the ignored `competitors/` folder at the repo root; it must not be committed or pushed.
- **Credits are explicit.** The engine is **mpv/libmpv + FFmpeg + libass**; say so openly in
  user/developer docs and keep the desktop entry `Comment` mentioning libmpv. Do not hide or
  downplay the engine or claim we implement decoders/renderers.
- **Do not write a custom decoder or GPU renderer for v1.** libmpv/FFmpeg handles media and
  libass renders our ASS overlay. We own the controller, config, playback state and UX.
- **No external Blood dependencies and no new C/FFI surface for features.** Write our own
  minimal direct libmpv FFI in `src/mpv.blood`: `extern service` declarations + `package.blood`
  `Ffi` symbol allowlist + `Link { libs: ["mpv"] }`. No C bridge sources, no copied `mpv/*.h`
  headers. MPRIS/D-Bus is implemented in pure Blood over `std.sys.Unix`/`Net`/`Poll` — do not
  add a D-Bus library, GIO/FDO dependency or new FFI symbols for it.
- **Only `src/mpv.blood` touches raw pointers/FFI.** Everything above it uses owned Blood values
  and typed events.
- **v1 UI = mpv-owned video window + ASS overlay** via `osd-overlay` (plus input sections,
  client messages and a text input section). Do not start a custom window/OpenGL renderer; that
  remains deferred to a later milestone.
- **Pin toolchain**: Blood 0.0.26. Do not float `main`.
- **Linux/Wayland first** (niri and Hyprland). Nix flake + modules are first-class; keep the Nix
  closure to Blood toolchain + clang/lld + libmpv (`mpv-unwrapped`, no yt-dlp/scripts wrapper),
  no headers/C bridge. Package/AppImage builds are x86_64-only for release artifacts; flake
  outputs are native-only (x86_64-linux/aarch64-linux).
- **License MIT.** Only add code you have the right to license as MIT; keep attribution when
  adapting permissively licensed code. Never copy GPL code.
- **Never test GUI playback inside the user's live niri session without asking.** Use the
  headless Xvfb + nested sway harness (`scripts/gui-smoke.sh`, `scripts/screenshots.sh`) or
  `vo=null`/`ao=null` for automated checks.
- Keep credentials/URLs out of logs; no user scripts/ytdl by default; do not add `run`/`script`
  passthrough blindly. `input.conf` is not loaded; `mpv.conf` is parsed/validated by blood-mp and
  applied before CLI options (CLI wins; profiles/sections ignored). `mpv.conf` is startup-only;
  `config.conf` live-reloads and is persisted by the settings panel.

## Repository layout

```
src/mpv.blood           own direct libmpv FFI + owned wrapper (the only FFI file)
src/main.blood          entry, CLI/config wiring, exit codes, settings/persist helpers
src/cli.blood           CLI parsing (raw bytes + UTF-8), help/version, denied-option policy
src/config.blood        config.conf parsing/getters, comment-preserving save, paths
src/player.blood        playback façade: options, actions, observations, event loop, settings/
                        reload, study, resume, prompts, loop, window title, raw inputs
src/controller.blood    pure UI state/layout/hit-test/ASS drawing (no mpv), panels, text input
src/overlay.blood       osd-overlay + measurement helpers (on top of mpv.blood)
src/input.blood         input sections (mouse/keys/text) + key-binding/client-message decoding
src/look.blood          theme struct/scalars/default "blood" palette
src/themes.blood        built-in palettes (blood, clean, minimal, contrast, crimson)
src/ass.blood           pure ASS builders
src/library.blood       paths/URLs, natural sort, folder scan, M3U, resume store, recent helpers
src/subtitles.blood     SRT/VTT/ASS/SSA parsing, sidecar discovery, cue search, replay timing
src/mpris.blood         pure-Blood D-Bus/MPRIS 2.2 + ScreenSaver inhibit module
src/*_tests.blood       colocated Blood tests (no separate tests/ directory); 301
nix/                    package.nix, devshell.nix, blood.nix, cc-wrapper.nix, modules, mime list
packaging/              desktop entry, icon, AppImage AppRun
scripts/dev             fast dev loop (build/test/run/install-desktop/uninstall-desktop)
scripts/gui-smoke.sh    headless Xvfb+nested sway pixel-diff GUI smoke (+ scripts/smoke/pixdiff.py)
scripts/bench.sh        single-host startup/headless playback benchmark
scripts/bench-video.sh  headless real-video playback benchmark (optional guardrail thresholds)
scripts/bench-video-wayland.sh  headless Weston Wayland/GPU real-video benchmark (optional guardrails)
scripts/check-size.sh   binary size budget check + ELF section report (enforced in Linux CI/release)
scripts/cli-checks.sh   headless CLI/config path integration checks (enforced in Linux CI/release)
scripts/compat.sh       format/input compatibility matrix
scripts/screenshots.sh  headless screenshot + demo GIF generator (docs/screenshots)
scripts/release         Linux tarball + AppImage + SHA256SUMS builder
scripts/release-macos.sh macOS arm64 tarball builder
scripts/release-windows.ps1 Windows x86_64 zip builder (bundles libmpv-2.dll)
install.sh              release installer (checksum, --prefix, --uninstall, local tarball)
site/                   static landing page for GitHub Pages (no external assets/build step)
.github/workflows/      ci.yml, gui-smoke.yml, release.yml, pages.yml
docs/                   research, plan, spike, setup, CLI/runtime/controller/API, study, MPRIS,
                        benchmarks, compatibility, screenshots/
```

## Toolchain notes

- Blood 0.0.26 is installed at `~/.blood/bin/blood`; Nix dev shell provides the pinned toolchain.
- mpv **0.42.0** and libmpv client API **2.6.0** are installed on this machine and used by the
  Nix build; Linux CI uses Ubuntu 24.04 libmpv **0.37**. Supported libmpv floor is 0.37+
  (client API 2.x); key-binding client messages are handled in both the 5-argument
  (0.37–0.39) and 7-argument (0.40+) forms. Headers are not needed for direct FFI (only as
  documentation of the C ABI). We need the link/runtime library: `-lmpv` (`LIBRARY_PATH` to
  mpv's lib dir) and `libmpv.so.2` at runtime (`autoPatchelfHook`/RPATH or `LD_LIBRARY_PATH` in
  dev). Release tarballs require system `libmpv.so.2`; the AppImage bundles libmpv + non-glibc
  dependencies.
- `pkg-config --modversion mpv` may fail outside the dev shell; use the Nix store lib path or
  `nix develop`.
- Blood builds need Clang/LLD ≥ 16 (`BLOOD_CC`); the Nix flake wraps the compiler and sets the
  environment. Follow the flake/dev shell for local builds.
- `blood test` includes FFI/libmpv headless tests; tests are colocated in `src/*_tests.blood`
  and currently total **301** (the count is the same on Linux, macOS and Windows; Linux runs the
  MPRIS D-Bus socket tests, Windows skips the socketpair test, and macOS skips the daemon test
  when `dbus-daemon` is absent). Update this count when adding tests.
- Platform notes: Linux links `-lmpv` (`libmpv.so.2`), macOS links Homebrew mpv with an
  `/opt/homebrew/lib` rpath, Windows links an import library in `vendor/mpv` (CI copies
  `libmpv.dll.a` to `vendor/mpv/mpv.lib`) and needs `libmpv-2.dll` beside the exe and on the
  test DLL search path (CI copies it to `%SystemRoot%\System32` because cacheable test children
  scrub `PATH`). MPRIS and Wayland/X11 app options are Linux-only; config/resume paths follow
  platform defaults (Linux XDG, macOS Application Support, Windows AppData).

## Commands

```sh
nix develop            # Blood 0.0.26, clang/lld, libmpv, ffmpeg, ...
blood check
blood lint
blood test             # 301 tests; needs libmpv discoverable (Linux libmpv.so.2, macOS Homebrew mpv, Windows libmpv-2.dll)
blood build -o build/blood-mp

scripts/dev build      # blood check + blood build
scripts/dev test       # blood check + lint + tests
scripts/dev run film.mkv
scripts/dev install-desktop    # blood-mp-dev.desktop + icon in XDG data dir
scripts/dev uninstall-desktop
nix build              # -> result/bin/blood-mp (checkPhase runs lint + tests)
nix flake check --all-systems

scripts/gui-smoke.sh   # headless Xvfb + nested sway GUI smoke (never touches live session)
scripts/bench.sh       # single-host benchmark vs system mpv (vo=null/ao=null)
scripts/bench-video.sh # headless real-video benchmark (optional BENCH_MAX_* guardrails)
scripts/bench-video-wayland.sh # headless Weston Wayland/GPU benchmark (optional BENCH_MAX_* guardrails)
scripts/check-size.sh  # binary size budget (default 800 KiB) + ELF section report
scripts/cli-checks.sh   # headless CLI/config path integration checks
scripts/compat.sh      # fixture format/input matrix (lavfi/ffmpeg, temp dir)
scripts/screenshots.sh # headless screenshots + demo.gif into docs/screenshots
scripts/release --binary build/blood-mp --version 0.2.0 --out dist --require-appimage
SHASUMS: dist/SHA256SUMS; install.sh [--version V] [--prefix DIR] [--uninstall]
```

CI/release notes:

- `.github/workflows/ci.yml` — Linux (libmpv 0.37) check/lint/test/build/smoke/CLI-desktop
  checks + Nix (mpv 0.42) flake check/format/build/smoke.
- `.github/workflows/gui-smoke.yml` — Xvfb + nested sway GUI smoke and `compat.sh`.
- `.github/workflows/release.yml` — pushed `v*` tag builds/attaches
  `blood-mp-<version>-x86_64-linux.tar.gz`, `blood-mp-<version>-x86_64.AppImage`,
  `SHA256SUMS`; manual dispatch is a dry run. Requires `package.blood` version, tag and
  `CHANGELOG.md` `## [version]` section to match.
- `.github/workflows/pages.yml` — deploys `site/` to GitHub Pages on `main` changes under
  `site/` or manual dispatch (repository Pages source must be "GitHub Actions"; live at
  https://abeb021.github.io/blood-mp/). `site/` has no build step/external assets; keep its
  screenshots under `site/assets` in sync with `docs/screenshots` when updating docs images.
- Never push, tag or publish releases from an agent session unless explicitly asked.
