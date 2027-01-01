# M0 / v0.1 verification record (spike)

Spike date: 2026-12-29 · v0.1 verification update: 2026-12-30

This is the concise record of the M0 architecture spike and the v0.1 verification state required
by [`PLAN.md`](PLAN.md). The architecture is documented in [`RESEARCH.md`](RESEARCH.md); runtime
details in [`RUNTIME.md`](RUNTIME.md), the controller in [`CONTROLLER.md`](CONTROLLER.md), study
in [`STUDY.md`](STUDY.md), MPRIS in [`MPRIS.md`](MPRIS.md) and the binding API in
[`MPV_API.md`](MPV_API.md).

## Versions and environment

| Item | Value |
| --- | --- |
| Blood toolchain | 0.0.26 (pinned in `workspace.blood`) |
| Local mpv / libmpv | mpv 0.42.0, client API 2.6.0 |
| CI libmpv | Ubuntu 24.04 `libmpv-dev` (libmpv 0.37, client API 2.x); Nix CI build uses mpv 0.42 (flake nixpkgs) |
| Supported libmpv | 0.37–0.42 tested / client API 2.x; input decoding handles both 5-arg `key-binding` messages (0.37–0.39) and 7-arg messages (0.40+) |
| Session | NixOS, Wayland (niri); Hyprland is the other target |
| Build | pure Blood + direct libmpv FFI, no C bridge/headers, no external Blood deps |
| Engine credits | **mpv/libmpv + FFmpeg + libass**; blood-mp owns controller, config, study, MPRIS and packaging |

## What was spiked

1. **Own direct libmpv FFI** (`src/mpv.blood`): `extern service` declarations, an explicit
   `package.blood` symbol allowlist and `Link { libs: ["mpv"] }`. No C sources, no copied
   `mpv/*.h`, no external Blood packages; raw pointers stay inside `src/mpv.blood`. 20
   libmpv/libc symbols total; MPRIS adds none.
2. **mpv-owned window:** open a real video in mpv's own Wayland window (`vo=gpu-next`,
   `hwdec=auto-safe`, `wayland-app-id=blood-mp`, `osc=no`). Audio-only files (including
   album-art-only) also get a window (`force-window=yes`) and a compact audio card.
3. **ASS overlay via `osd-overlay`:** Blood generates ASS event payloads (controller bar, title
   chip, playlist/settings/tracks/study/prompt/idle/resume panels, audio card, tooltips, badges,
   error pill); `mpv_command_node` sends them with `format=ass-events`, change-gated by the
   overlay layer.
4. **Input sections and client messages:** `define-section ... force`, `enable-section`,
   `script-binding <client>/...`; mpv sends `key-binding` client messages decoded into typed key
   events, and observed properties (`mouse-pos`, `osd-dimensions`, `playlist`, playback state,
   touch points, `track-list`, `path`, `sub-delay`, `sub-text`/`sub-start`/`sub-end`) drive the
   pure controller/study runtime. A third text section handles typing in prompts/study.
5. **Pure modules + integration:** `controller`/`look`/`themes`/`ass` stay mpv-free and
   unit-tested; `library` (paths/folders/M3U/resume), `subtitles` (parse/sidecar/search) and
   `mpris` (pure-Blood D-Bus/MPRIS/ScreenSaver) are pure or capability-scoped Blood modules;
   `player`/`overlay`/`input`/`main` wire everything to libmpv.
6. **Nix + desktop:** package, dev shell, NixOS/Home Manager modules, desktop entry and icon;
   package links `mpv-unwrapped` (closure ~717 MiB instead of the ~964 MiB `mpv` wrapper with
   yt-dlp/scripts).

## Findings

- The architecture works on Wayland/niri: the mpv window, ASS controller overlay, keyboard/mouse
  bindings, panels, drag-and-drop and audio-only window are usable. Settings/themes, tracks/dual
  subtitles, dialogue study, open prompt/folders/M3U, playlist keyboard/scroll, idle/resume and
  compact audio are wired into the runtime and covered by headless tests.
- Automated verification is headless (`vo=null`, `ao=null`, generated `av://lavfi` media and
  synthetic/real input events); `blood check`/`blood lint` are clean and **297 Blood tests
  pass** (`src/*_tests.blood`, including libmpv FFI, overlay, player, controller, library,
  subtitles, themes and MPRIS tests). ASan/UBSan runs pass locally.
- Headless GUI verification: `scripts/gui-smoke.sh` runs a private Xvfb + nested sway session
  (`vo=wlshm`, `ao=null`), pixel-diffs play/pause/resume and playlist toggling, checks the
  audio-only window, clean quit and CLI exit codes; `.github/workflows/gui-smoke.yml` runs it
  (and `scripts/compat.sh`) on Ubuntu 24.04 with libmpv 0.37.
- Benchmarks (`scripts/bench.sh`, [`BENCHMARKS.md`](BENCHMARKS.md)): single-host headless
  comparison against mpv shows comparable startup and lower playback CPU/RSS for blood-mp's
  no-OSC defaults; numbers are single-host and exclude GUI/overlay cost.
- Format/input matrix (`scripts/compat.sh`, [`COMPATIBILITY.md`](COMPATIBILITY.md)): MP4 (H.264+
  AAC), MKV (MPEG-4+MP3), WebM (VP8+Vorbis), WAV, FLAC, MP3 and lavfi inputs pass with libmpv
  0.42 locally; untested formats/features are listed there.
- **mpv/libmpv + FFmpeg + libass** are used openly; desktop entry `Comment` mentions libmpv.
- `mpv.conf` is parsed/validated by blood-mp and applied between player defaults and CLI options
  so CLI options win; profiles/sections are ignored; `input.conf` is not loaded.
- Failed playlist entries skip to remaining valid entries; mouse movement wakes hidden controls;
  `Esc`/right-click closes panels/prompts or hides the controls as appropriate; first
  click/wheel works while hidden; command/playback/config failures surface in the in-window error
  pill and on stderr.
- `ui-fade=0` disables fade animation; `config.conf` live-reloads (~750 ms) and settings-panel
  writes preserve comments; metadata, config, playlist, subtitle, M3U, resume and D-Bus frame
  reads are capped.
- Release tooling builds a tarball (requires system libmpv.so.2 0.37+), a self-contained AppImage
  (bundled libmpv + non-glibc deps), `SHA256SUMS`, and `install.sh`; release.yml runs on `v*`
  tags; the static landing page is `site/` with Pages workflow (`pages.yml`), live at
  <https://abeb021.github.io/blood-mp/>. Screenshots (`docs/screenshots/`: main, playlist,
  settings, study, tracks, audio, idle, demo.gif) are headless captures.

## Known limits (v0.1)

- UI is ASS-only: rich primitives are limited to ASS vector/text; text widths are estimated
  (libass measures only while drawing). The measurement helper exists but layout does not use
  live `compute_bounds` results; overlay draws are full ASS payloads on dirty renders (no
  single-buffer/incremental optimization).
- Touch pinch zoom uses mpv's `touch-pos` properties and works on touchscreens; **touchpad pinch
  gestures are not exposed by mpv** (two-finger scroll over the video, or Ctrl+wheel, drives zoom
  instead).
- `input.conf` is not loaded, and the player's forced input sections override mpv's default
  bindings for the keys it binds. `mpv.conf` profiles/sections are ignored and it is not
  live-reloaded.
- Playlist panel supports keyboard selection, `PgUp`/`PgDn`, `Enter`, click and wheel scrolling,
  but there is no add/remove/reorder/save UI or recent-files UI (M3U loading works via the open
  prompt; `library.save_playlist` exists as an API). No chapters menu, speed menu, global A-B
  loop/loop-mode UI, or explicit secondary-subtitle picker (dual subtitles auto-pick the first
  non-primary subtitle track).
- Subtitle study searches sidecar files in full (`.srt`/`.vtt`/`.ass`/`.ssa`/`.sub`); embedded
  subtitles are captured live from rendered lines only (no container extraction/OCR/fuzzy
  search). No streaming catalog/IPTV features.
- `config.conf` settings persistence and live reload are implemented; `ui-accent`/`ui-font` are
  config-file only (no settings row). `--no-config` disables config load/save/reload but not the
  resume store.
- MPRIS 2.2 + ScreenSaver inhibit module is complete and tested; runtime wiring is implemented for v0.1. It uses a D-Bus session-bus path socket (abstract-only addresses unsupported by
  Blood 0.0.26 std) and disables silently when no bus is available.
- aarch64-linux is supported by the flake/package definition but local/CI verification is
  x86_64-linux; Nix package builds assert native (non-cross) builds. No custom window/renderer,
  TUI yet. (macOS arm64 and Windows x86_64 support was added in v0.2.0.)
