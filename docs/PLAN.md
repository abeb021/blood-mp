# Plan: blood-mp

`blood-mp` (Blood Media Player). Status: **v0.2.0 released; Linux x86_64/aarch64, macOS arm64
and Windows x86_64 supported; hardening ongoing.** M0, M1, M2 (v0.1 scope), M3 release
engineering and the v0.2 cross-platform/dev-binary items are complete; remaining items are listed
honestly below. Read [`RESEARCH.md`](RESEARCH.md) and
[`SPIKE.md`](SPIKE.md) first. The engine is **mpv/libmpv + FFmpeg + libass**, used openly; the
controller, config, study tools, MPRIS and packaging are Blood/Nix code.

## Guiding rule

Prove the riskiest mechanism first (**M0 spike**), then build the product around it. No external
Blood deps, no C bridge, no custom decoders, no own GPU renderer in v1.

---

## M0 — Toolchain + direct libmpv binding + overlay + input spike (completed; see `docs/SPIKE.md`)

Goal: on this machine (NixOS, niri/Wayland, mpv 0.42.0), build a Blood program that links libmpv
directly, opens a video in **mpv's own window**, draws a Blood-generated ASS overlay on it, and
receives a mouse click from an mpv input section. Nothing else matters until this works.

### M0.1 Toolchain and Nix environment
- [x] Install **Blood 0.0.26** for local dev, pin `0.0.26` everywhere (`workspace.blood`, CI, docs).
- [x] Create `workspace.blood`, `package.blood` and a Nix `flake.nix` devShell with Blood 0.0.26,
      clang, lld (≥16), git, cacert, Python 3, `mpv-unwrapped`/libmpv 0.42 (lib + runtime dep; no
      headers, no C sources) and ffmpeg for generating test clips.
- [x] Link test: `package.blood` declares `Ffi { symbols: [<exact mpv symbols>], linux: Link {
      libs: ["mpv"] } }`; binary links with no C files compiled.
- [x] `blood check`, `blood lint`, `blood test` work from the devShell.

### M0.2 Direct libmpv binding sanity (`src/mpv.blood`)
- [x] Minimal `src/mpv.blood`: `extern service` for libmpv lifecycle/option/property/command/
      event/hook/error/client-name functions; owned wrapper returning Option/typed errors.
- [x] Test: headless player (`vo=null`/`ao=null`), generated media, wait for events, confirm
      version/client API string and error text mapping.
- [x] Add `mpv_observe_property`, `mpv_unobserve_property`, `mpv_command_node`,
      `mpv_free_node_contents`, `mpv_client_name`, node map construction for `osd-overlay`;
      `mpv_hook_add`/`mpv_hook_continue`.
- [x] Ensure all raw pointers stay inside `src/mpv.blood`; no `std.ffi`/extern in other files.

### M0.3 mpv window under niri
- [x] Open generated media with `vo=gpu-next`, `hwdec=auto-safe`, `osc=no`, `title=...`,
      `wayland-app-id=blood-mp`, `idle=once`.
- [x] Confirm the window appears and plays under the user's niri session (asked before GUI test);
      automated checks use headless `vo=null`/`ao=null` and later Xvfb+nested sway.
- [x] Record defaults and headless behavior in `docs/SPIKE.md`.

### M0.4 Overlay + input
- [x] Send `osd-overlay` via `mpv_command_node` with ASS events; verify draw and clear.
- [x] Register mouse/keyboard input with `define-section` + `enable-section`, `script-binding
      <client-name>/...`, and confirm `MPV_EVENT_CLIENT_MESSAGE` `key-binding` payloads (5-arg on
      libmpv 0.37–0.39, 6-arg synthetic, 7-arg on 0.40+).
- [x] Observe `mouse-pos` and `osd-dimensions`; hit-test controls; external subtitle loading via
      `--sub-file` and track switching (`j`/`a`/`v`) work.

### M0.5 Record results
- [x] Write `docs/SPIKE.md` with exact commands, versions, failures and chosen defaults. Update
      `RESEARCH.md`/`AGENTS.md` with anything that changed.

**M0 exit criteria:** one command builds pure Blood + direct libmpv FFI (no external Blood deps,
no C sources) and plays a test clip in an mpv window; a Blood overlay is visible and reacts to a
click/key; all commands documented from a clean shell. **Met.**

---

## M1 — Usable v1 (mpv window + Blood controller) — completed

Target: a daily-usable player for local files on niri/Hyprland.

- [x] `src/main.blood`: CLI (`FILE|URL...`, raw-byte args, `--config-dir`, `--no-config`,
      `--help`, `--version`, `--`), exit-code contract (`0` ok/help/version, `1`
      playback/libmpv failure, `2` CLI/config error), wiring, clean shutdown (`Player.close`).
- [x] `src/player.blood`: playback façade over `src/mpv.blood`:
  - open/append/replace playlist; next/prev; stop; end-of-file behavior
  - observe state (28 tokens incl. `track-list`, `path`, `sub-delay`, `sub-text`/`start`/`end`,
    playlist, fullscreen, buffering, speed, sub-visibility; chapters not observed/surfaced)
  - tracks/subtitles helpers; external subtitle add (via `--sub-file`/aliases); speed; seek
    exact/relative; raw `loadfile` bytes
  - error surface (missing file, bad URL, unsupported, libmpv init failure) via stderr and
    in-window error pill
- [x] `src/look.blood` + `src/themes.blood` + `src/config.blood`:
  - default "blood" theme plus four alternate palettes (`clean`, `minimal`, `contrast`, `crimson`)
  - `config.conf` parse (comments, `key=value`), comments-preserving save
  - `mpv.conf` parsed/validated by blood-mp and applied between player defaults and CLI options
    (CLI wins; profiles/sections ignored); `input.conf` is not loaded; `--no-config`,
    `--config-dir`
  - deny/validate dangerous options; no dangerous pass-through by default
  - **v0.1:** settings UI (`F2`) persists edits with `Config.set_key` and `config.conf` live-reloads
    (~750 ms poll); `ui-accent`/`ui-font` are file-only.
- [x] `src/controller.blood` (pure): state, layout, hit testing, target actions, ASS output:
  - bottom bar: play/pause, prev/next, seek bar (hover, drag, preview time), time display,
    volume/mute, fullscreen, playlist button, settings button
  - auto-hide after idle, fade in/out; `ui-fade=0` disables fading; visibility modes
    `auto`/`always`/`never`
  - keyboard keys (Space, arrows, f, m, q, speed, subtitles/tracks shortcuts, zoom, playlist
    panel, subtitle delay, prompt/study/tracks/settings); mouse click/drag/wheel/double-click
  - mouse cursor handling
- [x] `src/overlay.blood` + `src/input.blood`: overlay send/measure; define/enable/disable input
      sections (mouse, keys, text); decode client messages; tests.
- [x] Menus v1:
  - [x] Playlist panel with click, keyboard selection (`Up`/`Down`, `PgUp`/`PgDn`, `Enter`),
        wheel scroll, follows playback.
  - [x] Tracks panel `F3`: Audio/Subtitles tabs, `Off` row, track picking, dual subtitles
        (`secondary-sid` auto-pick), CC/CC2 badges.
  - [x] Settings & themes panel `F2`: 12 rows (style, visibility, scale, hide delay, fade,
        hide previous/next/volume, subtitle size/background/dual/delay), live apply/persist.
  - [x] Dialogue study `F4`: sidecar discovery/search, live caption capture, jump/replay/loop.
  - [ ] Chapters menu (not implemented; chapters are not observed yet).
- [x] Error/diagnostics: in-window error pill and stderr messages; `--version`/`--help` clean.
- [x] Unit tests: controller/layout/hit-test/ASS snapshots, config parse/comments, CLI parse,
      clock format, key mapping, themes, library, subtitles, MPRIS — colocated
      `src/*_tests.blood`, **299 tests** total.
- [x] Integration tests: `vo=null`/`ao=null` CLI/libmpv runs; generated media; exit codes;
      overlay command accepted; track switch; subtitle add; missing file; playlist failure
      continuation; settings/reload; study; resume; prompt/M3U; raw inputs.
- [x] `flake.nix` package + devShell builds a Nix binary with `libmpv` runtime dependency;
      `nix build` green on x86_64-linux; package/dev shell link `mpv-unwrapped`.

**M1 exit criteria:** on niri, `blood-mp film.mkv` plays with a working Blood controller
(mouse + keyboard), playlist, subtitles/audio tracks, config persistence, and tests/CI pass.
Documented as "v0.1.0 — usable". **Met.**

---

## M2 — Real player / nice UX (v0.1 scope complete; remaining items future)

- [x] Playlist panel: click, keyboard selection, `PgUp`/`PgDn`, `Enter`, wheel scroll,
      drop-to-replace playlist, open prompt for folders/URLs/M3U.
- [ ] Playlist editing: add/remove/reorder/play-now, save playlist UI, recent-files UI and an
      explicit file-browser panel (experimental library APIs `save_playlist`/recent helpers exist;
      M3U loading works through the open prompt).
- [x] Resume/watch-later: persistent resume store + Resume/Start over prompt
      (`${XDG_STATE_HOME:-$HOME/.local/state}/blood-mp/resume.tsv`).
- [ ] Chapters menu; speed menu; global A-B loop; loop-mode UI (study line loop exists;
      MPRIS `LoopStatus`/`Shuffle` depend on runtime wiring).
- [x] Screenshot via mpv's default `s` binding (`--screenshot`-style options pass through).
- [x] Subtitle UX: external files (`--sub-file`, sidecar discovery for study), offset adjust
      (`Alt+Left/Right`, Settings, `sub-delay`), subtitle search in current file (sidecar full
      file; embedded via live capture), dual subtitles (secondary track auto-pick). No explicit
      secondary-track picker, no embedded-stream extraction/OCR, no fuzzy search.
- [x] Streaming: open URL via CLI/open prompt/MPRIS, HLS/DASH via mpv (depends on libmpv build),
      buffer pill. No streaming catalog/IPTV/network settings section; no credential-logging
      audit beyond keeping URLs out of diagnostic output.
- [x] Look/settings menu with live reload when editing `config.conf`; five built-in palettes;
      `ui-accent`/`ui-font` via config + live reload (no settings row).
- [x] Drag-and-drop files onto window (delegated to mpv `drag-and-drop=auto`; no custom visual
      drop overlay yet; Wayland modifier behavior for Shift+drop is not guaranteed).
- [x] Idle screen, compact audio card for audio-only/album-art-only inputs, dynamic window title.
- [x] NixOS + Home Manager modules, desktop file (Comment mentions libmpv), icons, MIME
      associations, default flags (HM `defaultForVideo` opt-in default false registers video
      defaults and added associations via `lib.mkDefault`; NixOS module default true gated on
      `xdg.mime.enable`; HM owns/backs up `mimeapps.list`; native-only builds; closure links
      `mpv-unwrapped`).
- [x] MPRIS/D-Bus media controls (`org.mpris.MediaPlayer2.blood_mp`, `playerctl`/media keys,
      metadata/status/seek/volume/fullscreen/loop/shuffle/OpenUri/Quit, ScreenSaver inhibit) in
      pure Blood (`src/mpris.blood`) with runtime wiring landing for v0.1.
- [x] Benchmarks vs mpv: `scripts/bench.sh` and real-video `scripts/bench-video.sh`,
      [`BENCHMARKS.md`](BENCHMARKS.md) (single-host; headless X11 video output + ASS overlay,
      no GPU/Wayland compositor cost).
- [x] Compatibility matrix: `scripts/compat.sh`, [`COMPATIBILITY.md`](COMPATIBILITY.md)
      (fixtures + input checks; untested items listed honestly).
- [x] Headless compositor GUI smoke: `scripts/gui-smoke.sh` + `gui-smoke.yml` (private Xvfb +
      nested sway, pixel-diff play/pause/resume, playlist toggle, audio window, exit codes).
- [ ] Crash/exit-path coverage beyond the GUI smoke: SIGINT/SIGTERM kill paths, missing libmpv,
      file disappearance, corrupt file (partial: CLI error exits, missing-file playback and clean
      quit are covered; no dedicated signal/corruption test suite).
- [x] Screenshots (`scripts/screenshots.sh` headless generator; `docs/screenshots/` main,
      playlist, settings, study, tracks, audio, idle, demo.gif) and static landing page `site/`
      with Pages workflow.

---

## M3 — Release engineering (v0.1 complete except noted)

- [x] Versioning/changelog; release workflow triggered by `v*` tag (manual dispatch = dry run);
      release artifacts: tarball, self-contained AppImage bundling libmpv/non-glibc deps,
      `SHA256SUMS`; `install.sh` (checksum verification, `--prefix`, `--uninstall`, local
      tarball, `BLOOD_MP_BASE_URL`); release notes extracted from `CHANGELOG.md`.
- [x] CI: Linux unit/integration tests (libmpv 0.37), Nix build (mpv 0.42), GUI smoke workflow,
      release workflow, Pages workflow; Blood toolchain pinned. v0.2.0 added macOS arm64 and
      Windows x86_64 CI/release jobs, platform paths/fonts, and `devBinary` wrappers (Home
      Manager + NixOS). Dependency bump checklist still pending.
- [ ] Security notes: dedicated threat-model document and URL credential-redaction audit
      pending (partial: denylist and `mpv.conf` validation documented in CLI/RUNTIME; no
      scripts/ytdl/input.conf by default; bounded parsing; MPRIS argument validation).
- [x] Docs: README user manual (keys, config, flags, screenshots), troubleshooting, Nix install,
      CLI/RUNTIME/CONTROLLER/STUDY/MPRIS/MPV_API/BENCHMARKS/COMPATIBILITY, release/site notes.
- [x] Static landing page in `site/` and GitHub Pages workflow (`pages.yml`, source = GitHub
      Actions); live at <https://abeb021.github.io/blood-mp/>; no external assets/fonts, no build
      step, content readable without JavaScript.

---

## M4 — Optional / later

- [ ] Embedded/custom renderer mode (Blood window + libmpv render API; revisit Blood Linux
      external-texture support).
- [ ] Terminal-only mode (`--tui`) on same core.
- [x] macOS arm64 + Windows x64 builds (v0.2.0: CI, release packaging, platform paths/fonts).
- [ ] Self-update, plugins/extensions, thumbnails, casting/DLNA.
- [ ] Report Blood issues found (e.g. extern/FFI edges, Nix toolchain) upstream.
- [ ] Performance/architecture follow-ups: cached/incremental ASS single-buffer rendering for
      overlay redraws (currently full `State.draw()` on dirty renders), aarch64 CI runner,
      accessibility/minimum-window-size work, touchpad pinch if mpv exposes it.
- [ ] Streaming catalog/IPTV and network settings UI; explicit secondary-subtitle picker;
      embedded subtitle extraction beyond live capture; chapters/speed/loop-mode menus; playlist
      editing/recent-files UI.

---

## Release checklist (v0.2.0, 2026-12-30)

- [x] macOS arm64 + Windows x86_64 support in code, `package.blood` link settings, CI jobs and
      release workflow (macOS tarball requires Homebrew mpv; Windows zip bundles libmpv-2.dll).
- [x] `programs.blood-mp.devBinary` in Home Manager and NixOS modules replaces the `blood-mp`
      command, desktop entry and MIME handlers with the checkout binary; `blood-mp-dev` alias.
- [x] Landing page updated for Download-first hero, OS detection/direct downloads, platform
      install tabs, devBinary docs and platform FAQ.
- [x] CHANGELOG 0.2.0 finalized; 289 tests pass on Linux, macOS and Windows; releases published
      for Linux x86_64 (`tar.gz` + AppImage), macOS arm64 and Windows x86_64 with combined
      `SHA256SUMS`.

## Release checklist (v0.1.0, 2026-12-30)

- [x] Land and verify hardening/audit fixes and runtime integration (settings/live reload, tracks,
      study, prompt/M3U, playlist keyboard, idle/resume/audio, raw paths, window title); docs
      consistent with merged behavior.
- [x] Decide/config UX gaps for v0.1: playlist panel scroll/keyboard/selection, settings/themes,
      tracks/dual subtitles, study, idle/window title, compact audio, resume prompt; documented
      remaining gaps.
- [x] Config persistence/live reload wired (settings panel + 750 ms reload); settings rows
      documented; `mpv.conf` startup-only; `--no-config` behavior documented.
- [x] CHANGELOG finalized for 0.1.0 (2026-12-30), release workflow and artifacts configured
      (tarball/AppImage/SHA256SUMS/install.sh), LICENSE/third-party notes clear (mpv/libmpv,
      FFmpeg, libass linked dynamically, MIT code).
- [x] CI workflows configured for Linux (libmpv 0.37), Nix (mpv 0.42), GUI smoke, release and
      Pages; tested libmpv/Blood versions recorded; aarch64 status documented honestly (declared,
      not CI-built). Final green CI run is the release gate at tag time.
- [x] MPRIS module + v0.1 runtime wiring (parallel branch landing before release) and docs
      (`docs/MPRIS.md`, RUNTIME/README/CHANGELOG).
- [x] Screenshots, benchmarks and compatibility docs committed; landing page/site assets ready.

## Next steps (after v0.2.0)

1. Collect user feedback/bug reports; add regression tests for any runtime issues found in real
   Wayland sessions (niri/Hyprland).
2. Playlist editing/recent-files UI, chapters menu, speed/loop-mode UI (and global A-B loop).
3. Subtitle study follow-ups: embedded subtitle extraction where feasible, explicit secondary
   track picker, fuzzy/regex options if useful.
4. Streaming/network UX if desired (HLS/DASH are already mpv's job; catalog/IPTV is new scope).
5. Performance: evaluate cached/incremental ASS payload generation for overlay redraws; measure
   visible-overlay cost (bench script intentionally measures headless only).
6. Add aarch64 CI runner and crash/signal-path test coverage; dedicated security/threat-model
   notes and URL credential-redaction audit; dependency bump checklist.
