# Plan: blood-mp

`blood-mp` (Blood Media Player). Status: **v1 implemented and usable (0.1.0); hardening/audit
fixes and polish in progress.** M0 and M1 are complete (remaining gaps are noted below); M2/M3
are partially done. Read [`RESEARCH.md`](RESEARCH.md) and [`SPIKE.md`](SPIKE.md) first.

## Guiding rule

Prove the riskiest mechanism first (**M0 spike**), then build the product around it. No external
Blood deps, no C bridge, no custom decoders, no own GPU renderer in v1.

---

## M0 — Toolchain + direct libmpv binding + overlay + input spike (completed; see `docs/SPIKE.md`)

Goal: on this machine (NixOS, niri/Wayland, mpv 0.42.0), build a Blood program that links libmpv
directly, opens a video in **mpv's own window**, draws a Blood-generated ASS overlay on it, and
receives a mouse click from an mpv input section. Nothing else matters until this works.

### M0.1 Toolchain and Nix environment
- [x] Install **Blood 0.0.26** for local dev (official tarball or `blood toolchain install`),
      pin `0.0.26` everywhere (`workspace.blood`, CI, docs).
- [x] Create `workspace.blood`, `package.blood` and a Nix `flake.nix` devShell with:
      - Blood compiler 0.0.26 (proot wrapper like `~/Programming/bloodshell/packaging/package.nix`)
      - `clang`, `lld` (≥16), `git`, `cacert`, Python 3 (test helpers)
      - `mpv`/libmpv 0.42.0 (lib + runtime dep; **no headers needed**, no C sources; package and
        dev shell use `mpv-unwrapped`)
      - `ffmpeg` for generating test clips (`sway`/`weston` not needed for the current
        headless `vo=null`/`ao=null` tests)
- [x] Link test: `package.blood` declares `Ffi { symbols: [<exact mpv symbols>], linux: Link {
      libs: ["mpv"] } }`; get `-lmpv` found via `LIBRARY_PATH`/wrapped compiler and confirm
      binary links with no C files compiled.
- [x] `blood check`, `blood lint`, `blood test` work from the devShell.

### M0.2 Direct libmpv binding sanity (`src/mpv.blood`)
- [x] Write minimal `src/mpv.blood`: `extern service` for `mpv_create`, `mpv_initialize`,
      `mpv_terminate_destroy`, `mpv_set_option_string`, `mpv_get_property_string`, `mpv_free`,
      `mpv_command`, `mpv_error_string`, `mpv_wait_event`; owned wrapper returning Option/typed
      errors.
- [x] Test: create an audio-only player (`ao=null`), load the generated WAV, wait for
      `.EndFile` EOF, return 0. Confirm version/client API string and error text mapping.
- [x] Add `mpv_observe_property`, `mpv_unobserve_property`, `mpv_command_node`,
      `mpv_free_node_contents`, `mpv_client_name`, node map/array construction for
      `osd-overlay`; `mpv_hook_add`/`mpv_hook_continue` implemented as well.
- [x] Ensure all raw pointers stay inside `src/mpv.blood`; no `std.ffi`/extern in other files.

### M0.3 mpv window under niri
- [x] Open a generated MP4 (`ffmpeg -f lavfi -i testsrc2=... -f lavfi -i sine=...`) with options
      `vo=gpu-next`, `hwdec=auto-safe`, `osc=no`, `title=...`, `wayland-app-id=blood-mp`,
      `idle=once`.
- [x] Confirm the window appears and plays under the user's niri session (ask before GUI test);
      automated checks use headless `vo=null`/`ao=null` instead of a nested compositor.
- [x] Record defaults (`vo=gpu-next`, `hwdec=auto-safe`, default GPU API) and headless behavior
      in `docs/SPIKE.md`.

### M0.4 Overlay + input
- [x] Send `osd-overlay` via `mpv_command_node` with a simple ASS box/text. Verify it draws over
      the video; clear it with `format: none`.
- [x] Register mouse input with `define-section` + `enable-section`, using
      `script-binding <client-name>/press` (`mpv_client_name`), and confirm
      `MPV_EVENT_CLIENT_MESSAGE` arrives with the `key-binding` payload (5-arg on libmpv
      0.37–0.39, 7-arg on 0.40+).
- [x] Observe `mouse-pos` and `osd-dimensions`; hit-test a fake button; external subtitle
      loading via `--sub-file` and track switching (`j`/`a`/`v`) work.

### M0.5 Record results
- [x] Write `docs/SPIKE.md` with exact commands, versions, failures and chosen defaults. Update
      `RESEARCH.md`/`AGENTS.md` with anything that changed.

**M0 exit criteria:** one command builds pure Blood + direct libmpv FFI (no external Blood deps,
no C sources) and plays a test clip in an mpv window; a Blood overlay is visible and reacts to a
click/key; all commands documented from a clean shell. **Met.**

---

## M1 — Usable v1 (mpv window + Blood controller)

Target: a daily-usable player for local files on niri/Hyprland.

- [x] `src/main.blood`: CLI (`FILE|URL...`, `--config-dir`, `--no-config`, `--help`, `--version`,
      `--`), exit-code contract (`0` ok/help/version, `1` playback/libmpv failure, `2`
      CLI/config error), wiring, clean shutdown (`Player.close`).
- [x] `src/player.blood`: playback façade over `src/mpv.blood`:
      - open/append/replace playlist; next/prev; stop; end-of-file behavior
      - observe state snapshot: pause, mute, volume, time-pos, duration, title, tracks,
        chapters, playlist, fullscreen, buffering, speed, sub-visibility (chapters not yet
        observed/surfaced)
      - tracks/subtitles helpers; external subtitle add (via `--sub-file`); speed; seek
        exact/relative
      - error surface (missing file, bad URL, unsupported; libmpv init failure) via stderr and
        in-window error pill
- [x] `src/look.blood` + `src/config.blood`:
      - default look (single clean theme first; add alternates later)
      - `config.conf` parse (comments, `key=value`), comments-preserving save helper
      - `mpv.conf` parsed/validated by blood-mp and applied between player defaults and CLI
        options (CLI wins; profiles/sections ignored); `input.conf` is not loaded;
        `--no-config`, `--config-dir`
      - validate every unknown option; no dangerous pass-through by default
      - Note: `Config.set_key`/`save` is a library helper; there is no settings UI or config
        persistence UI yet.
- [x] `src/controller.blood` (pure): state, layout, hit testing, target actions, ASS output:
      - bottom bar: play/pause, prev/next, seek bar (hover, drag, preview time), time display,
        volume/mute, fullscreen, playlist button
      - auto-hide after idle, fade in/out; show on mouse move/pause/seek; `ui-fade=0` disables
        fading
      - keyboard keys (Space, arrows, f, m, q, speed, subtitles/tracks shortcuts, zoom, playlist
        panel; mpv defaults where practical); mouse click/drag/wheel, click-on-video pause
      - mouse cursor handling; double-click fullscreen
- [x] `src/overlay.blood` + `src/input.blood`: overlay send/measure; define/enable/disable input
      sections; decode client messages; tests.
- [ ] Menus v1: tracks (audio/subtitle), chapters (if present), basic settings (look/speed),
      playlist queue next/prev indicator. (Partial: playlist panel with click-to-play exists;
      track/chapter/settings menus still pending.)
- [x] Error/diagnostics: in-window error pill and stderr messages; `--version`/`--help` clean;
      `BLOOD_MP_DEBUG` optional logs not implemented yet.
- [x] Unit tests: controller/layout/hit-test/ASS snapshots, config parse/comments, CLI parse,
      clock format, key mapping — colocated `src/*_tests.blood`, 139 tests total.
- [x] Integration tests: `vo=null`/`ao=null` CLI/libmpv runs; generated media; exit codes;
      overlay command accepted; track switch; subtitle add; missing file; playlist failure
      continuation.
- [x] `flake.nix` package + devShell builds a Nix binary with `libmpv` runtime dependency;
      `nix build` green on x86_64-linux; package/dev shell link `mpv-unwrapped`.

**M1 exit criteria:** on niri, `blood-mp film.mkv` plays with a working Blood controller
(mouse + keyboard), playlist, subtitles/audio tracks, config persistence, and tests/CI pass.
Documented as "v0.1.0 — usable". **Core playback/UI/tests met; config persistence UI and
track/chapter menus remain M2 items; hardening/audit fixes are in progress.**

---

## M2 — Real player / nice UX

- [ ] Playlist panel: add/remove/reorder/play-now; open dialog or path/file-browser UI (mpv
      drag-drop + typed path; decide); recent files. (Partial: click-to-play playlist panel,
      drop-to-replace playlist.)
- [ ] Chapters menu; A-B loop; speed menu; loop modes; screenshot; watch-later/resume.
      (Screenshot works via mpv's default `s` binding; rest pending.)
- [ ] Subtitle UX: load external file, offset adjust, subtitle search in current file, dual
      subtitles (primary + secondary; mpv `secondary-sub-*`) — differentiator. (Partial:
      `--sub-file`, `v`/`j`/`a` hotkeys.)
- [ ] Streaming: open URL, HLS/DASH via mpv, cache/buffer indicator, network section in settings;
      no credential logging. (Partial: URLs open via mpv; buffer pill exists.)
- [ ] Look/settings menu with live reload when editing `config.conf`; multiple built-in looks.
- [x] Drag-and-drop files onto window (delegated to mpv `drag-and-drop=auto`; no visual drop
      affordance yet; Wayland modifier behavior for Shift+drop is not guaranteed).
- [x] NixOS + Home Manager modules, desktop file, icons, MIME associations, default flags
      (HM `defaultForVideo` opt-in, default false; NixOS module default true, gated on
      `xdg.mime.enable`; HM owns/backs up `mimeapps.list` when enabled; native-only package
      builds; closure links `mpv-unwrapped`).
- [ ] Tanjun Desktop integration: launch/ipc group; optional palette/font sync.
- [ ] MPRIS/D-Bus media controls (`playerctl` compatibility) if feasible in Blood.
- [ ] Benchmarks vs mpv: start, memory, CPU, dropped frames, controller hidden/visible; record in
      `bench/` and README.
- [ ] Crash/exit-path tests (kill, SIGINT/SIGTERM, missing libmpv, file disappearance, corrupt
      file) and headless compositor CI job. (Partial: CI runs headless playback/CLI exit-code
      smoke checks and a Nix job.)

---

## M3 — Release engineering

- [ ] Versioning/changelog; sign/tag `v0.1.0`; release build artifacts (Nix first, then Linux
      tarball/AppImage with bundled libmpv if feasible).
- [x] CI: Linux unit + integration + Nix build; macOS later; Blood toolchain pinned; dependency
      bump checklist. (CI covers `blood check`/lint/tests, headless playback smoke, CLI exit
      codes, desktop-file validation, shellcheck and a Nix job; macOS is out of scope for now;
      bump checklist pending.)
- [ ] Security notes: media threat model, no scripts/ytdl default, option allowlist, URL
      credential redaction. (Partial: denylist and `mpv.conf` validation documented in
      CLI/RUNTIME; dedicated notes pending.)
- [x] Docs: README user manual (keys, config, flags), troubleshooting, Nix install.

---

## M4 — Optional / later

- [ ] Embedded/custom renderer mode (Blood window + libmpv render API; revisit Blood Linux
      external-texture support / issue #420).
- [ ] Terminal-only mode (`--tui`) on same core.
- [ ] macOS arm64 + Windows x64 builds.
- [ ] Self-update, plugins/extensions, thumbnails, casting/DLNA.
- [ ] Report Blood issues found (e.g. extern/FFI edges, Nix toolchain) upstream.

---

## Release checklist (pending, v0.1.0)

- [ ] Land and verify hardening/audit fixes (runtime/config/controller robustness, Nix/CI) and
      keep docs consistent with the merged behavior.
- [ ] Decide/adjust remaining v1 UX gaps: playlist panel scroll/keyboard/close-outside/overlap,
      small-viewport/hit-target/contrast polish, idle state/window title, End/Esc semantics.
- [ ] Config/settings direction: either wire persistence/live reload or keep documenting it as a
      library helper only; keep documented config keys limited to implemented ones.
- [ ] Add CHANGELOG, finalize version/tag, release workflow and artifacts; confirm LICENSE and
      third-party license notes for distributed artifacts.
- [ ] CI green on all jobs (Linux + Nix); record tested libmpv/Blood versions; document aarch64
      verification status honestly.

## Next steps

1. Merge/verify the parallel audit fixes (runtime, controller, Nix, CI, docs) and record any
   contract changes in `docs/RUNTIME.md`/`docs/SPIKE.md`.
2. UX/P1 polish from the UX audit: playlist panel scrolling/keyboard/close-on-outside/overlap,
   responsive hit targets and contrast, idle state, window title, Esc/fullscreen/End behavior,
   track/settings menus (or keep hotkey-only scope documented).
3. Settings/config persistence UI and live reload (`Config.set_key`/save), or explicitly defer.
4. Prepare the v0.1.0 release checklist above.
