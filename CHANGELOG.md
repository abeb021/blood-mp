# Changelog

All notable changes to blood-mp are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Landing-page player demo:** `site/` now has a `#demo` section with a browser recreation of
  the Blood controller (auto-hiding bar, seamless title marquee, seek/volume, dual subtitles and
  badges, five themes, Settings categories with sliders/choices/switches/inline editing, the
  10-second UI-scale Keep/Revert guard, Tracks, Dialogue search, Playlist and fullscreen) over
  three local 20 s clips — Harbor Fog, North Station and Rain Window — selectable with a Clip
  selector, each with its own title and seven-cue English/French subtitle script (MP4 + WebM
  fallback + poster each, switching at 0:02 and preserving play/pause; WebM fallbacks encoded
  natively with smear's VP9 + Opus path, no FFmpeg), plus a **Recorded native app** mode
  showing an 11.6 s recording
  of the real binary in a headless Xvfb + sway session. The recreation is explicitly labeled as
  HTML/CSS/JavaScript, not the native Blood binary; phone- and small-tablet-width viewports
  default to the recording, the mode switch works both ways, and no-JS visitors get a native
  video element (the Harbor Fog clip). The hero's large static screenshot showcase was removed,
  so the demo player is the first visual on the page. Native screenshots and `demo.gif` were
  regenerated from the Harbor Fog and North Station clips with the new per-clip subtitles
  (site captures 1600×900, docs 1280×720). All assets stay local: no remote fonts, scripts,
  analytics or third-party requests.
- **Tests:** 301 automated tests (up from 293), covering the full-width title slot and
  marquee phase/activity rules, hierarchical settings root/sub-pages, slider drag/release and
  choice hits/actions, inline value editing/canonicalization, `Ctrl+V` paste
  sanitization/UTF-8 caps, input-section paste bindings and paste routing.
- **Optimization pass (startup, memory, binary size, allocations):**
  - **Binary size:** release/Nix/CI builds now use
    `blood build --release --opt=z --lto=full --strip-blame` (with an automatic non-LTO
    `--opt=z --strip-blame` fallback in `scripts/dev` for non-Clang-named `BLOOD_CC` wrappers).
    The stripped Linux x86_64 ELF shrinks from **1,309,064 to 677,248 bytes (−48.3%)**
    in the optimization pass and is **700,808 bytes (−46.5%)** including the UI, clipboard and
    animation additions below (Nix generic CPU LTO build ~0.70 MB, non-LTO fallback ~744 KB); the release
    tarball drops by about 39%. The `macOS` tarball uses deterministic `gzip -n -9`.
  - **Startup:** input sections are installed before `loadfile`, core playback/media
    observations stay ordered with load, and interactive/UI observations are deferred until
    `Loaded`; theme/resume-path environment work overlaps media loading; the text input section
    is defined on demand; sidecar subtitle scanning and resume-store loading are deferred until
    needed; file-launched sessions start with the overlay hidden until interaction, pause or a
    modal state. Blood-side startup work is only ~4–5 ms of the ~100 ms first-frame path (most
    is dynamic loading of libmpv/FFmpeg/libass and the mpv/X11 pipeline).
  - **Memory:** passive playback no longer allocates mpv's full-frame OSD draw cache
    (~8.3 MB) or libass frame bitmaps at launch; the overlay is created on first pointer/key
    interaction, pause, buffering, resume prompt, panel or error. Measured playing PSS dropped
    ~18 MB in the paired 3-run capture, with playing RSS ~17 MB lower while watching; idle
    memory is unchanged or slightly lower.
  - **Allocations/refactoring:** controller/ASS draw builds into pre-sized byte buffers
    directly (2 allocations per main controls frame instead of 354; ~8.6× fewer bytes; mouse-pos
    handling 200→1 allocations per 100 events), zero-copy overlay sync, allocation-free
    color/flag/hex parsing, borrowed-byte JSON property parsing, single-pass layout/theme work,
    deduplicated MPRIS/player/controller/library helpers and removed dead code. ASS payload
    output is byte-for-byte unchanged and the test suite passes.
  - **Guardrails:** `scripts/check-size.sh` enforces an **800 KiB** binary budget and prints an
    ELF section breakdown; `scripts/cli-checks.sh` covers CLI/config path edge cases;
    `scripts/bench-video.sh` accepts optional startup/idle-PSS/playing-PSS thresholds; CI and
    release workflows run the size budget and headless checks.

- `scripts/bench-video-wayland.sh`, a reproducible headless Weston (`--backend=headless
  --renderer=gl`) real-video benchmark for the Linux Wayland/GPU path (`gpu-next` + direct
  VAAPI decode), measuring the same startup/memory/CPU/frame/thread metrics as
  `scripts/bench-video.sh` with an isolated temp runtime/state and reliable Weston/temp cleanup.
  Both real-video benchmarks accept an optional `BENCH_MAX_PLAY_CPU` threshold alongside the
  existing `BENCH_MAX_*` guardrails; usage and reproduction steps are documented in
  `docs/BENCHMARKS.md` and `docs/SETUP.md`.
- `scripts/bench-video.sh`, a Performance table in `README.md` (real 1080p60 playback versus
  default `mpv` with its OSC/scripts frontend) and the full real-video section in
  `docs/BENCHMARKS.md`:
  headless Xvfb X11 playback of a 1080p60 H.264/AAC clip measuring startup to first frame, idle
  and playing PSS/RSS, CPU on one core, dropped frames, FPS, threads and process count, with
  methodology and caveats.
- **Wayland GPU benchmark:** `scripts/bench-video-wayland.sh` — reproducible isolated headless
  Weston GL benchmark on the real Wayland/GPU path (`gpu-next` + direct `vaapi[nv12]`), with
  startup/idle/playing PSS/RSS/CPU/frames-dropped/FPS/thread/process metrics, optional lock/guard
  thresholds including `BENCH_MAX_PLAY_CPU`, explicit-westone path lookup and cleanup; plus
  `BENCH_MAX_PLAY_CPU` support in `scripts/bench-video.sh`. `docs/BENCHMARKS.md` documents the
  Wayland API comparison and optimization results.
- **Optimization guardrails:** `scripts/check-size.sh` reports binary size, budget usage and
  ELF section sizes (largest first) and enforces the 800 KiB budget in Linux CI and the Linux
  release job; `scripts/bench-video.sh` accepts optional `BENCH_MAX_STARTUP_MS`,
  `BENCH_MAX_IDLE_PSS_MB` and `BENCH_MAX_PLAY_PSS_MB` thresholds without changing measurement
  semantics. Usage, baseline size and section shares are documented in `docs/BENCHMARKS.md` and
  `docs/SETUP.md`. Added `scripts/cli-checks.sh`, a fast headless integration check for
  `--config-dir` paths with spaces, `--no-config` precedence, empty/missing values, the
  `--config-dir=--strange` form and relative `XDG_CONFIG_HOME` fallback, run in Linux CI and the
  release job.

### Changed

- **Home Manager module MIME associations:** `programs.blood-mp.defaultForVideo = true` now
  registers the 13 common video MIME types in `xdg.mimeApps.associations.added` as well as
  `xdg.mimeApps.defaultApplications` (both with `lib.mkDefault`, so explicit `xdg.mimeApps`
  choices still win). Other `xdg.mimeApps` entries are no longer needed to keep blood-mp in
  "Open With" lists.
- **Wayland/OpenGL CPU defaults:** Linux now also defaults to `cscale=bilinear` (chroma
  upsampling; luma scale remains lanczos) and applies `wayland-internal-vsync=no` when the
  effective GPU API is OpenGL (runtime-probed with a `wayland-disable-vsync=yes` fallback for
  libmpv 0.37; explicit `mpv.conf`/CLI overrides win). Profiling showed the residual CPU was
  mpv's OpenGL `vo` thread (~24M instructions/s), not Blood's event loop (~0.2M, <0.5%);
  `time-pos` lazy observation was tested and rejected (<1% effect). Paired Wayland A/B:
  instructions/s −15%, `vo` thread −32%, VO wakeups 220–240/s→~60/s, playing CPU
  15.57%→14.60%, playing PSS 93.0→92.3 MB, startup 136.8→130.1 ms; 0 dropped frames at 60 fps.
- **Linux Wayland/GPU default:** Linux builds now default to `gpu-api=opengl` (still
  `vo=gpu-next` with `hwdec=auto-safe`; `--gpu-api=vulkan` or `mpv.conf` overrides it). Headless
  Weston GL experiments with `weston --backend=headless --renderer=gl` on the Intel GPU showed
  OpenGL cuts startup from ~510 ms to ~274 ms and playing PSS from ~136 MB to ~91 MB (idle PSS
  96→56 MB) versus Vulkan auto on this host, while keeping direct `vaapi[nv12]` decode; as-shipped
  blood-mp vs default mpv measured **313 vs 588 ms** startup, **55 vs 103 MB** idle PSS, **90 vs
  144 MB** playing PSS and **149 vs 193 MB** RSS at 60 fps / 0 dropped frames (playing CPU 18.1%
  vs 12.0% of one core). Full experiment tables are in `docs/BENCHMARKS.md`.
- **Fixed `ui-visibility=always` busy-loop:** `wait_timeout` returned `0.0` forever once the
  auto-hide deadline passed in `always` mode, spinning the Blood main thread (~93% CPU; visible
  overlay CPU measured ~110% before vs ~27% after the fix on the Wayland GL path, hidden ~17%).
  It now skips the auto-hide deadline for `always`; a regression assertion is in
  `player_tests.blood`. Visible overlay cost after the fix is ~9 MB PSS / ~11 MB RSS / ~10 pp CPU.
- **Lower memory for file playback:** launching media now starts with the controller overlay
  hidden (`Session.start_loading`), skipping the idle-card flash and unused initial
  `osd-overlay` send until real pointer/key activity or a modal state (pause, buffering, resume
  prompt, panels, error pill) wakes the UI; `ui-visibility=always` still shows it immediately
  and the idle screen is unchanged when no media is loaded. mpv's full-frame OSD draw cache
  is no longer allocated just from a passive launch, removing the ~11 MB playing PSS gap.
- **Title fills its control-row slot and marquees seamlessly when long:** the media title now
  owns the full gap between the volume slider (or mute when volume is hidden) and the
  right-aligned time label, adapting to the viewport scale. A title that fits is centered in
  that slot and clipped to it; a wider title uses the standard seamless ticker pattern: the
  title is duplicated with a `TITLE_MARQUEE_GAP = 48`-unit gap, scrolled left linearly at
  `TITLE_MARQUEE_SPEED = 56` units/s, and wraps modulo `text_width + gap` while the second copy
  takes the first copy's exact starting position, so there is no end pause, rewind or visible
  jump. Both copies are clipped to the slot with an ASS `\clip` rectangle. The bar stays at its
  compact `bar_height = 64` and `time` stays shrink-wrapped next to the menu button. Overflow
  detection and phase-driven offset are pure controller helpers (`title_overflow`,
  `title_offset`, `title_period`, `State.title_marquee_active`, `State.advance_title`,
  `State.reset_title_scroll`); the player wakes at a 33 ms tick only while a marquee is
  actually animating and resets the phase when the title changes or controls hide.
- **Settings became a two-level panel with sliders and segmented choices:** `F2` now opens
  three category cards — **Appearance** (5 settings), **Controls** (3) and **Subtitles** (4) —
  instead of a long flat list. `→`/`Enter` or a click opens a category; `Esc` or the header back
  button returns to the categories; `↑`/`↓` selects and `←`/`→` steps. Sub-pages use larger
  54-unit rows with generous hit targets following common slider/stepper UX guidance: numeric
  rows (UI scale, hide delay, fade, subtitle size, subtitle delay) get a wide click/drag slider
  with the value pill above it (linked coarse slider + fine text input); choice rows (Style and
  Visibility) get large segmented buttons showing all options for one-click selection; booleans
  keep On/Off switches (made larger). A slider press previews the quantized value in the pill
  and moves the knob live; release applies it (snapping to each setting's step). Clicking a
  value or pressing `Enter` starts inline keyboard editing routed through the existing text
  section (with paste support): `Enter` validates/canonicalizes and applies (clamping numeric
  ranges and accepting theme/visibility names case-insensitively), `Esc` cancels, and invalid
  input keeps the field open with an accent warning. Headers show a `Settings › Category`
  breadcrumb and footers show context keycap hints. Categories and page helpers are pure
  (`settings_category_*`, `settings_page_*`, `settings_global_row`, `settings_slider_*`,
  `settings_choice_*`); actions `SettingsEnter`/`SettingsBack`/`SettingsEdit*` and targets
  `SettingSlider`/`SettingChoice`/`SettingsBack` keep layout, hit testing, keyboard and mouse
  routing in sync. All 12 persisted settings and their config keys are unchanged.
- **UI scale recovery cap:** `ui-scale` is now clamped to `0.5–2.0` (was `0.5–3.0`) in
  config loading, settings inline edits/sliders, runtime canonicalization and `Theme.scale_for`.
  Existing configs with a larger value load as `2.0` so the settings panel and controls stay
  on-screen and `F2` can always lower the scale again, instead of locking the UI out at an
  extreme size.
- **Clipboard paste (`Ctrl+V`):** `Ctrl+v`/`Ctrl+V` are bound in both the keys and text input
  sections (`PASTE_BINDING = "paste"`). With the open prompt or study search active, clipboard
  text is sanitized (CR/LF/TAB and repeated spaces collapsed, ends trimmed, capped at 2048 UTF-8
  bytes on a codepoint boundary) and appended; with no text field active, `Ctrl+V` opens the
  open prompt prefilled so a copied path/URL can be submitted immediately. Clipboard text is
  read through mpv's clipboard bridge (`update-clipboard text 2000` + `clipboard/text`), so it
  uses mpv's Wayland/X11/Windows/macOS backends without new Blood dependencies, FFI symbols,
  external processes or C code; older libmpv builds without the clipboard command/property
  simply ignore paste. New tests cover sanitization/size caps, input section bindings, prompt
  and study paste routing and the 12-row settings layout.
- **Touchpad zoom:** mouse wheel / two-finger scroll over empty video now zooms the picture
  smoothly (`WHEEL_ZOOM_STEP = 0.15` log2 units per wheel unit); wheel over the bar/title
  adjusts volume and over panels navigates rows. `Ctrl+wheel` still zooms from any position
  (`±0.15` per unit). Touchscreen pinch still uses mpv's `touch-pos`; touchpad pinch gestures
  remain unavailable because mpv's Wayland backend does not expose
  `zwp_pointer_gesture_pinch_v1`, so touchpads use two-finger scrolling over the video instead.
- **Landing page:** hero now reads “A media player built on Blood” and leads with Blood
  (mpv/FFmpeg/libass are credited under the engine section and footer); the hero has one
  **Download** button that jumps to the Install section and a **GitHub** button with the
  GitHub mark; the header Download link also jumps to Install, and the OS-detected direct
  download buttons/hero platform links were removed. Mouse/controls copy documents
  wheel-over-video zoom and the touchpad pinch limitation.

### Fixed

- The open prompt and subtitle study search now accept Unicode characters such as `ñ`.
  Dropped characters could cause the player to open a different file.

## [0.2.0] - 2026-12-30

Adds native macOS arm64 and Windows x86_64 support, local development-binary
wrappers, and a cross-platform download-first landing page.

### Added

- **macOS arm64 and Windows x86_64 builds:**
  - Platform-aware config and resume paths: `~/Library/Application Support/blood-mp` on
    macOS, `%APPDATA%\blood-mp` and `%LOCALAPPDATA%\blood-mp` on Windows (with
    `USERPROFILE` fallbacks), while Linux keeps XDG behavior.
  - Platform default controller fonts (`Helvetica Neue`/`Menlo` on macOS, `Segoe UI`/`Consolas`
    on Windows, `Noto Sans`/`Noto Sans Mono` on Linux) when `ui-font` is unset, and Windows path
    handling for `path_join`, `dirname`, `basename`, `stem`, `extension_lower`, `~` expansion,
    relative M3U entries and `file:///C:/` URLs.
  - `package.blood` links Homebrew libmpv with an `/opt/homebrew/lib` rpath on macOS and an
    import library from `vendor/mpv` on Windows. Linux-only runtime integrations (MPRIS/D-Bus,
    Wayland/X11 app options) are gated to Linux; macOS and Windows use mpv's native window.
  - CI jobs build, lint, test and smoke-run on macOS 15 arm64 with Homebrew mpv and on Windows
    Server 2025 x86_64 with the bundled `libmpv-2.dll`.
  - Release workflow now builds `blood-mp-<version>-macos-arm64.tar.gz` (requires
    `brew install mpv`) and `blood-mp-<version>-windows-x86_64.zip` (includes `libmpv-2.dll`)
    alongside the Linux tarball and AppImage, with one combined `SHA256SUMS` from a publish job.
- **Development binaries without switching:** the Home Manager and NixOS modules now offer
  `programs.blood-mp.devBinary`. When set, a wrapper package keeps the normal `blood-mp`
  command and `blood-mp.desktop` ID (including launchers, file associations and MIME handlers)
  but executes the checkout binary directly; `scripts/dev build` updates it in place and the
  `blood-mp-dev` command remains as an alias. Non-Nix users keep `scripts/dev install-desktop`.
- **Website:** the static landing page now puts the Download action in the hero with
  OS-detected direct downloads, lists Linux, macOS and Windows downloads and install steps
  side by side, documents `devBinary`, and updates the FAQ for platform paths and tests. Still
  no external scripts, fonts, styles or analytics.
- **Tests:** 289 automated tests (up from 285), including macOS/Windows path and config
  resolution, platform default fonts, and a Windows guard for the MPRIS socketpair test.

## [0.1.0] - 2026-12-30

Initial release: a native Linux/Wayland media player written in Blood 0.0.26 on top of
**mpv/libmpv + FFmpeg + libass**. blood-mp owns the controller, config, panels and study tools;
the playback engine and subtitle/overlay rendering come from libmpv, FFmpeg and libass.

### Added

- Direct libmpv FFI binding in `src/mpv.blood` (explicit symbol allowlist, `Link { libs: ["mpv"] }`,
  typed events); no C bridge, no copied headers and no external Blood dependencies. Supports
  libmpv 0.37–0.42 (client API 2.x), including both the 5-argument (0.37–0.39) and 7-argument
  (0.40+) key-binding client messages, and `command_bytes` for non-UTF-8 Linux paths.
- mpv-owned video window (native Wayland on niri/Hyprland, `vo=gpu-next`, `hwdec=auto-safe`,
  `force-window=yes` for audio-only files) with a Blood-generated ASS controller overlay:
  bottom control bar, seek tooltips, clickable seek/volume controls, auto-hide/fade, title chip,
  speed/zoom/subtitle badges, buffering pill and an in-window error pill.
- **Settings & themes panel (`F2`)** with 12 rows: five built-in palettes (`blood`, `clean`,
  `minimal`, `contrast`, `crimson`), `ui-visibility` (`auto`/`always`/`never`), UI scale, hide
  delay, fade, show/hide prev/next/volume, subtitle size/background, dual subtitles and subtitle
  delay. Changes apply live and persist to `config.conf` with a comment/order/line-ending
  preserving editor; external `config.conf` edits reload automatically (~750 ms poll). Invalid
  reloads keep the previous config and show an error pill.
- **Tracks panel (`F3`)** with Audio/Subtitles tabs, an `Off` row for subtitles, click/keyboard
  track picking (`aid`/`sid`), automatic secondary subtitle selection (`secondary-sid`) for
  dual subtitles, and `CC` / `CC off` / `CC2` / delay status badges.
- **Dialogue study panel (`F4`)**: sidecar discovery next to local media (`.srt`, `.vtt`,
  `.ass`, `.ssa`, `.sub`; exact names first, then qualified variants), live capture of rendered
  embedded subtitles via `sub-text`/`sub-start`/`sub-end`, case-insensitive word-AND search and
  timestamp lookup (up to 50 results), `Enter` to jump, `r` to replay the selected/current line
  with a 250 ms lead-in, `l` to toggle line loop, and status notes for sidecar/live sources.
- **Open prompt (`o`)**: open URLs, files, folders (scanned in natural order for media files)
  and M3U/M3U8 playlists (`.pls` via the same line-based reader), with leading `~`/`~/`
  expansion; errors surface in the error pill.
- **Playlist keyboard and scroll**: `Tab`/`l` panel with `Up`/`Down` selection, `PgUp`/`PgDn`
  paging, `Enter` to play the selected row, click-to-play and mouse-wheel scrolling; selection
  follows playback when the panel is closed.
- **Idle screen, resume and compact audio mode**: launching with no inputs (or after the last
  entry finishes) shows a centered idle card with an Open action; local playback progress is
  saved to `${XDG_STATE_HOME:-$HOME/.local/state}/blood-mp/resume.tsv` and offered via a
  Resume/Start over prompt; audio-only/album-art-only inputs get a compact centered audio card
  with the full controller.
- **MPRIS 2.2 and ScreenSaver inhibit** in pure Blood (`src/mpris.blood`, no new FFI or D-Bus
  dependencies): v0.1 exports `org.mpris.MediaPlayer2.blood_mp` on the session bus for
  `playerctl`/media keys, with `Metadata`, `PlaybackStatus`, `Position`, `Volume`, `Rate`,
  `LoopStatus`, `Shuffle`, capability flags, `Seek`, `SetPosition`, `OpenUri`, `Play`/`Pause`/
  `PlayPause`/`Stop`/`Next`/`Previous`, `Raise`, `Quit`, writable properties and
  `PropertiesChanged` signals; `org.freedesktop.ScreenSaver` inhibition is held while playing.
  MPRIS is optional: if no session bus is reachable the player runs normally.
- Dynamic window title `<media-title> — blood-mp` (sanitized, capped, fallback `blood-mp`), and
  raw-byte positional arguments so non-UTF-8 Linux filenames play.
- CLI: `--help`, `--version`, `--config-dir`, `--no-config`, `--`, mpv-style option pass-through
  and exit codes `0` (ok/help/version), `1` (playback/libmpv failure) and `2` (CLI/config error).
- Configuration: `config.conf` keys `ui-style`, `ui-accent`, `ui-scale`, `ui-hide-delay`,
  `ui-fade` (`0` disables fading), `ui-font`, `ui-visibility`, `ui-hide-previous/next/volume`,
  `sub-font-size`, `sub-background`, `sub-secondary`, `sub-delay`, plus `sub-*`/`osd-*`
  pass-through to mpv; validated `mpv.conf` applied between built-in player defaults and CLI
  options (CLI wins; profiles/sections ignored); `input.conf` is never loaded.
- Controls: click-to-pause, drag seek/volume, wheel volume, zoom keyboard/Ctrl+wheel/touch
  pinch, double-click fullscreen, subtitle/audio cycling, `Alt+Left/Right` subtitle delay,
  `Up`/`Down` context navigation and a dedicated text input section while typing in prompts or
  study search.
- Packaging and release: desktop entry (Comment mentions libmpv) and scalable icon; Nix flake
  package, dev shell, NixOS and Home Manager modules with MIME associations; tag-driven release
  workflow producing `blood-mp-<version>-x86_64-linux.tar.gz` (requires system `libmpv.so.2`),
  self-contained `blood-mp-<version>-x86_64.AppImage` (bundles libmpv and non-glibc deps),
  `SHA256SUMS`, and `install.sh` (`curl | sh`, SHA-256 verification, `--version`, `--prefix`,
  `--uninstall`, local tarball support).
- Verification and docs tooling: headless Xvfb + nested sway GUI smoke with pixel-diff checks
  (`scripts/gui-smoke.sh`), compatibility fixture matrix (`scripts/compat.sh`,
  `docs/COMPATIBILITY.md`), single-host benchmark (`scripts/bench.sh`, `docs/BENCHMARKS.md`),
  headless screenshot/GIF generator (`scripts/screenshots.sh`), CI Linux (libmpv 0.37) + Nix
  (mpv 0.42) workflows, GUI smoke workflow, release workflow and GitHub Pages workflow.
- Static landing page in `site/` (no external assets/fonts/analytics, no build step,
  progressive-enhancement local JS) deployed to https://abeb021.github.io/blood-mp/ with local
  screenshots in `site/assets`.
- **285 Blood tests** covering CLI, config, controller/layout/hit-testing, ASS output, themes,
  overlay, input, player/runtime, library/M3U/resume, subtitle study, MPRIS wire protocol and
  dispatch (plus a private dbus-daemon integration test) and libmpv FFI; ASan/UBSan runs pass
  locally.

### Changed

- Runtime integration wires settings/live reload, tracks/dual subtitles, study sidecar + live
  capture, open prompt/folders/M3U, playlist selection, idle screen, resume store, compact audio,
  dynamic window title, raw path loading and MPRIS; observed properties expanded to 28 tokens
  (`track-list`, `path`, `sub-delay`, `sub-text`, `sub-start`, `sub-end`).
- Controller exposes settings/tracks/study/prompt/playlist/idle/resume/audio-card state, layout,
  hit targets, actions and drawing; wheel over open panels scrolls the panel; status badges
  cover subtitles and delay.
- Hardened runtime: `mpv.conf` parser/validator, accumulating list options, capped metadata,
  playlist, subtitle, M3U, resume and config reads, error surfacing through stderr plus the
  error pill, and reliable control visibility (mouse movement wakes controls, `Esc`/right-click
  closes panels/prompts or hides the controls, first click/wheel works while hidden).
- Controller/overlay optimization: pointer-driven dirty gating, throttled time updates (~8 Hz),
  dirty-gated overlay sends, fade-aware 33 ms ticks and 250 ms idle waits.
- Nix package links `mpv-unwrapped` (no yt-dlp/script wrapper), uses `autoPatchelfHook` for
  `libmpv.so.2`, runs lint and tests (285) in `checkPhase` through the RPATH-injecting compiler
  wrapper, and declares native x86_64-linux/aarch64-linux support.

### Fixed

- Compatibility with libmpv 0.37–0.42: removed the mpv 0.42-only
  `input-builtin-drag-and-drop` option and handle old/new key-binding client message shapes.
- Playlist continuation after failed entries, zoom/touch handling, drag-and-drop defaults,
  seek-knob hit testing, fade-related visibility edge cases, error-pill state updates, subtitle
  delay/`Off` row sync, live-cue deduplication and config reload rollback on parse errors.
- Nix/CI packaging fixes, MIME module defaults (Home Manager `defaultForVideo` opt-in, NixOS
  default gated on `xdg.mime.enable`) and dev desktop entry path quoting.

### Security

- Security denylist rejects dangerous CLI and `mpv.conf` options (`run`, `script*`, `input-ipc*`,
  `log-file`, `config`, `load-*`, `ytdl*`, `input-conf*`, `tls-verify`), including aliases,
  list-action suffixes and `no-` forms.
- Safe libmpv defaults: `config=no`, `load-scripts=no`, `ytdl=no`; `input.conf` is not loaded and
  unsafe `mpv.conf` files are ignored with a warning.
- Bounded parsing throughout (media titles, playlist rows, subtitle cues, M3U entries, resume
  entries/keys, config reads, D-Bus frame size) and MPRIS argument/property validation; no new
  C/FFI or scripting surface for MPRIS.

### Notes

- Linux x86_64 release tarballs require a system `libmpv.so.2` (0.37+) at runtime; the AppImage
  bundles libmpv and its non-glibc dependencies (system glibc is still required). NixOS/Home
  Manager users should use the flake package, which links `mpv-unwrapped`.
- MPRIS requires a D-Bus session bus; abstract-only socket addresses are not supported by Blood
  0.0.26's standard library, so path sockets (`DBUS_SESSION_BUS_ADDRESS=unix:path=...`, or
  `$XDG_RUNTIME_DIR/bus`) are used.
- libmpv/client API 0.37 (CI, Ubuntu 24.04) through 0.42.0 (local/Nix) is tested; aarch64-linux
  is declared by the flake/package but is not built in CI.

[0.2.0]: https://github.com/abeb021/blood-mp/releases/tag/v0.2.0
[0.1.0]: https://github.com/abeb021/blood-mp/releases/tag/v0.1.0
