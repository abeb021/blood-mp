# Working on blood-mp

Blood Media Player: a libmpv-based media player written in Blood. Read
[`docs/RESEARCH.md`](docs/RESEARCH.md), [`docs/PLAN.md`](docs/PLAN.md) and
[`docs/SPIKE.md`](docs/SPIKE.md) before changing anything. Module details live in
[`docs/CLI.md`](docs/CLI.md), [`docs/RUNTIME.md`](docs/RUNTIME.md),
[`docs/CONTROLLER.md`](docs/CONTROLLER.md) and [`docs/MPV_API.md`](docs/MPV_API.md).

## Current stage

**v1 implemented and usable; active hardening/audit fixes and polish in progress.** The core
runtime (CLI/config, direct libmpv FFI, mpv-owned window, ASS controller overlay, input sections,
playlist panel, error pill), tests (139 Blood tests), Nix package/modules and desktop entry exist.
Do not regress the working player; update docs when behavior or contracts change.

## Hard constraints

- **Do not write a custom decoder.** libmpv/FFmpeg handles media. We own the controller, config,
  playback state and UX.
- **No external Blood dependencies.** Write our own minimal direct libmpv FFI in
  `src/mpv.blood`: `extern service` declarations + `package.blood` `Ffi` symbol allowlist +
  `Link { libs: ["mpv"] }`. No C bridge sources, no copied `mpv/*.h` headers.
- **Only `src/mpv.blood` touches raw pointers/FFI.** Everything above it uses owned Blood values
  and typed events.
- **v1 UI = mpv-owned video window + ASS overlay** via `osd-overlay` (plus input sections and
  client messages). Do not start a custom window/OpenGL renderer; that remains deferred to a
  later milestone.
- **Pin toolchain**: Blood 0.0.26. Do not float `main`.
- **Linux/Wayland first** (niri and Hyprland). Nix flake + modules are first-class; keep the Nix
  closure to Blood toolchain + clang/lld + libmpv (`mpv-unwrapped`, no yt-dlp/scripts wrapper),
  no headers/C bridge. Package builds are native-only (x86_64-linux/aarch64-linux).
- **License MIT.** Only add code you have the right to license as MIT; keep attribution when
  adapting permissively licensed code. Never copy GPL code.
- **Keep notes about other projects out of git.** Put any competitive/prior-art research in the
  ignored `competitors/` folder at the repo root; it must not be committed or pushed.
- **Never test GUI playback inside the user's live niri session without asking.** Use a headless
  or nested compositor or `vo=null`/`ao=null` for automated checks.
- Keep credentials/URLs out of logs; no user scripts/ytdl by default; do not add `run`/`script`
  passthrough blindly. `input.conf` is not loaded; `mpv.conf` is parsed/validated by blood-mp and
  applied before CLI options (CLI wins; profiles/sections ignored).

## Repository layout

```
src/mpv.blood           own direct libmpv FFI + owned wrapper (the only FFI file)
src/main.blood          entry, CLI/config wiring, exit codes
src/cli.blood           CLI parsing, help/version, denied-option policy
src/config.blood        config.conf parsing/getters, comment-preserving save, paths
src/player.blood        playback façade: options, actions, observations, event loop
src/controller.blood    pure UI state/layout/hit-test/ASS drawing (no mpv)
src/overlay.blood       osd-overlay + measurement helpers (on top of mpv.blood)
src/input.blood         input section definitions + key-binding/client-message decoding
src/look.blood          look/theme definitions and scalar helpers
src/ass.blood           pure ASS builders
src/*_tests.blood       colocated Blood tests (no separate tests/ directory)
nix/                    package.nix, devshell.nix, blood.nix, modules, mime list
packaging/              desktop entry + icon
scripts/dev             fast dev loop (build/test/run/install-desktop/uninstall-desktop)
docs/                   research, plan, spike record, setup, CLI/runtime/controller/API
```

## Toolchain notes

- Blood 0.0.26 is installed at `~/.blood/bin/blood`; Nix dev shell provides the pinned toolchain.
- mpv **0.42.0** and libmpv client API **2.6.0** are installed on this machine; CI uses Ubuntu
  24.04 libmpv **0.37**. Supported libmpv floor is 0.37+ (client API 2.x); key-binding client
  messages are handled in both the 5-argument (0.37–0.39) and 7-argument (0.40+) forms. Headers
  are not needed for direct FFI (only as documentation of the C ABI). We need the link/runtime
  library: `-lmpv` (`LIBRARY_PATH` to mpv's lib dir) and `libmpv.so.2` at runtime
  (`autoPatchelfHook`/RPATH or `LD_LIBRARY_PATH` in dev).
- `pkg-config --modversion mpv` may fail outside the dev shell; use the Nix store lib path or
  `nix develop`.
- Blood builds need Clang/LLD ≥ 16 (`BLOOD_CC`); the Nix flake wraps the compiler and sets the
  environment. Follow the flake/dev shell for local builds.
- `blood test` includes FFI/libmpv headless tests; tests are colocated in `src/*_tests.blood` and
  currently total 139.

## Commands

```sh
nix develop            # Blood 0.0.26, clang/lld, libmpv, ffmpeg, ...
blood check
blood lint
blood test             # 139 tests; needs libmpv.so.2 discoverable
blood build -o build/blood-mp

scripts/dev build      # blood check + blood build
scripts/dev test       # blood check + lint + tests
scripts/dev run film.mkv
scripts/dev install-desktop    # blood-mp-dev.desktop + icon in XDG data dir
scripts/dev uninstall-desktop
nix build              # -> result/bin/blood-mp
```
