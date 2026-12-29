# Working on blood-mp

Blood Media Player: a libmpv-based media player written in Blood. Read
[`docs/RESEARCH.md`](docs/RESEARCH.md) and [`docs/PLAN.md`](docs/PLAN.md) before changing anything.

## Current stage

**Research complete; implementation in progress.** Follow `docs/PLAN.md` (M0 spike first).

## Hard constraints

- **Do not write a custom decoder.** libmpv/FFmpeg handles media. We own the controller, config,
  playback state and UX.
- **No external Blood dependencies.** Write our own minimal direct libmpv FFI in
  `src/mpv.blood`: `extern service` declarations + `package.blood` `Ffi` symbol allowlist +
  `Link { libs: ["mpv"] }`. No C bridge sources, no copied `mpv/*.h` headers.
- **Only `src/mpv.blood` touches raw pointers/FFI.** Everything above it uses owned Blood values
  and typed events.
- **v1 UI = mpv-owned video window + ASS overlay** via `osd-overlay` (plus input sections and
  client messages). Do not start a custom window/OpenGL renderer until the spike proves this and
  a later milestone asks for it.
- **Pin toolchain**: Blood 0.0.26. Do not float `main`.
- **Linux/Wayland first** (niri and Hyprland). Nix flake + modules are first-class; keep the Nix
  closure to Blood toolchain + clang/lld + libmpv, no headers/C bridge.
- **License MIT.** Only add code you have the right to license as MIT; keep attribution when
  adapting permissively licensed code. Never copy GPL code.
- **Keep notes about other projects out of git.** Put any competitive/prior-art research in the
  ignored `competitors/` folder at the repo root; it must not be committed or pushed.
- **Never test GUI playback inside the user's live niri session without asking.** Use a headless
  or nested compositor or `vo=null`/`ao=null` for automated checks.
- Keep credentials/URLs out of logs; no user scripts/ytdl by default; do not add `run`/`script`
  passthrough blindly.

## Planned layout

```
src/mpv.blood           own direct libmpv FFI + owned wrapper (the only FFI file)
src/main.blood          entry, CLI, wiring, exit codes
src/player.blood        playback façade over mpv.blood
src/controller.blood    pure UI state/layout/hit-test/ASS drawing (no mpv)
src/overlay.blood       osd-overlay + measurement helpers (on top of mpv.blood)
src/input.blood         input section definitions + client-message decoding
src/config.blood        config parsing/validation, comments-preserving save
src/look.blood          look/theme definitions and config template
src/ass.blood           ASS builders
tests/                  Blood tests; pure logic first
nix/                    package.nix, modules, devShell
docs/                   research, plan, setup
```

## Toolchain notes

- Blood 0.0.26 is installed at `~/.blood/bin/blood`; Nix dev shell provides the pinned toolchain.
- mpv **0.42.0** and libmpv client API **2.6.0** are installed on this machine. Headers are not
  needed for direct FFI (only as documentation of the C ABI). We need the link/runtime library:
  `-lmpv` (`LIBRARY_PATH` to mpv's lib dir) and `libmpv.so.2` at runtime
  (`autoPatchelfHook`/RPATH or `LD_LIBRARY_PATH` in dev).
- `pkg-config --modversion mpv` may fail outside the dev shell; use the Nix store lib path or
  `nix develop`.
- Blood builds need Clang/LLD ≥ 16 (`BLOOD_CC`); the Nix flake wraps the compiler and sets the
  environment. Follow the flake/dev shell for local builds.

## Commands

```sh
nix develop            # Blood 0.0.26, clang/lld, libmpv, ffmpeg, ...
blood check
blood lint
blood test
blood build -o build/blood-mp
nix build              # -> result/bin/blood-mp
```
