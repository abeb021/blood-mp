# Plan: blood-mp

`blood-mp` (Blood Media Player). Status: **research complete, implementation not started.** Read
[`RESEARCH.md`](RESEARCH.md) first.

## Guiding rule

Prove the riskiest mechanism first (**M0 spike**), then build the product around it. No external
Blood deps, no C bridge, no custom decoders, no own GPU renderer in v1.

---

## M0 — Toolchain + direct libmpv binding + overlay + input spike (do this first)

Goal: on this machine (NixOS, niri/Wayland, mpv 0.42.0), build a Blood program that links libmpv
directly, opens a video in **mpv's own window**, draws a Blood-generated ASS overlay on it, and
receives a mouse click from an mpv input section. Nothing else matters until this works.

### M0.1 Toolchain and Nix environment
- [ ] Install **Blood 0.0.26** for local dev (official tarball or `blood toolchain install`),
      pin `0.0.26` everywhere (`workspace.blood`, CI, docs).
- [ ] Create `workspace.blood`, `package.blood` and a Nix `flake.nix` devShell with:
      - Blood compiler 0.0.26 (proot wrapper like `~/Programming/bloodshell/packaging/package.nix`)
      - `clang`, `lld` (≥16), `git`, `cacert`, Python 3 (test helpers)
      - `mpv`/libmpv 0.42.0 (lib + runtime dep; **no headers needed**, no C sources)
      - `ffmpeg` for generating test clips (and `sway`/`weston` later for headless UI tests)
- [ ] Link test: `package.blood` declares `Ffi { symbols: [<exact mpv symbols>], linux: Link {
      libs: ["mpv"] } }`; get `-lmpv` found via `LIBRARY_PATH`/wrapped compiler and confirm
      binary links with no C files compiled.
- [ ] `blood check`, `blood lint`, `blood test` work from the devShell.

### M0.2 Direct libmpv binding sanity (`src/mpv.blood`)
- [ ] Write minimal `src/mpv.blood`: `extern service` for `mpv_create`, `mpv_initialize`,
      `mpv_terminate_destroy`, `mpv_set_option_string`, `mpv_get_property_string`, `mpv_free`,
      `mpv_command`, `mpv_error_string`, `mpv_wait_event`; owned wrapper returning Option/typed
      errors.
- [ ] Test: create an audio-only player (`ao=null`), load the generated WAV, wait for
      `.EndFile` EOF, return 0. Confirm version/client API string and error text mapping.
- [ ] Add `mpv_observe_property`, `mpv_unobserve_property`, `mpv_command_node`,
      `mpv_free_node_contents`, `mpv_client_name`, node map/array construction for
      `osd-overlay`; `mpv_hook_add`/`mpv_hook_continue` only if needed.
- [ ] Ensure all raw pointers stay inside `src/mpv.blood`; no `std.ffi`/extern in other files.

### M0.3 mpv window under niri
- [ ] Open a generated MP4 (`ffmpeg -f lavfi -i testsrc2=... -f lavfi -i sine=...`) with options
      `vo=gpu-next`, `hwdec=auto-safe`, `osc=no`, `title=...`, `wayland-app-id=blood-mp`,
      `idle=once`.
- [ ] Confirm the window appears and plays under the user's niri session (ask before GUI test);
      confirm a nested/headless compositor can run automated checks.
- [ ] Compare `gpu-api=vulkan` vs default/OpenGL on this machine; record chosen defaults and
      observed `hwdec-current`/`vo-configured` values.

### M0.4 Overlay + input
- [ ] Send `osd-overlay` via `mpv_command_node` with a simple ASS box/text. Verify it draws over
      the video; clear it with `format: none`.
- [ ] Register mouse input with `define-section` + `enable-section`, using
      `script-binding <client-name>/press` (`mpv_client_name`), and confirm `Event.Message`
      arrives with `["key-binding", "press", state, key, text, scale]`.
- [ ] Observe `mouse-pos` and `osd-dimensions`; hit-test a fake button; load an external `.srt`;
      verify track switching.

### M0.5 Record results
- [ ] Write `docs/SPIKE.md` with exact commands, versions, screenshots (optional), failures and
      chosen defaults. Update `RESEARCH.md`/`AGENTS.md` with anything that changed.

**M0 exit criteria:** one command builds pure Blood + direct libmpv FFI (no external Blood deps,
no C sources) and plays a test clip in an mpv window; a Blood overlay is visible and reacts to a
click/key; all commands documented from a clean shell.

---

## M1 — Usable v1 (mpv window + Blood controller)

Target: a daily-usable player for local files on niri/Hyprland.

- [ ] `src/main.blood`: CLI (`FILE|URL...`, `--config-dir`, `--no-config`, `--help`, `--version`,
      `--`), exit-code contract, wiring, clean shutdown (`Player.close`).
- [ ] `src/player.blood`: playback façade over `src/mpv.blood`:
      - open/append/replace playlist; next/prev; stop; end-of-file behavior
      - observe state snapshot: pause, mute, volume, time-pos, duration, title, tracks,
        chapters, playlist, fullscreen, buffering, speed, sub-visibility
      - tracks/subtitles helpers; external subtitle add; speed; seek exact/relative
      - error surface (missing file, bad URL, unsupported; libmpv init failure)
- [ ] `src/look.blood` + `src/config.blood`:
      - default look (single clean theme first; add alternates later)
      - `config.conf` parse (comments, `key=value`), comments-preserving save helper
      - optional `mpv.conf`, `input.conf`, `--no-config`, `--config-dir`
      - validate every unknown option; no dangerous pass-through by default
- [ ] `src/controller.blood` (pure): state, layout, hit testing, target actions, ASS output:
      - bottom bar: play/pause, prev/next, seek bar (hover, drag, preview time), time display,
        volume/mute, fullscreen, settings/menu buttons
      - auto-hide after idle, fade in/out; show on mouse move/pause/seek
      - keyboard keys (Space, arrows, f, m, q, speed, subtitles/tracks shortcuts; mpv defaults
        where practical); mouse click/drag/wheel
      - mouse cursor handling; double-click fullscreen/titlebar drag if feasible (test)
- [ ] `src/overlay.blood` + `src/input.blood`: overlay send/measure; define/enable/disable input
      sections; decode client messages; tests.
- [ ] Menus v1: tracks (audio/subtitle), chapters (if present), basic settings (look/speed),
      playlist queue next/prev indicator.
- [ ] Error/diagnostics: on-screen problem message, `--version`/`--help` clean, stderr messages,
      `BLOOD_MP_DEBUG` optional logs (no credentials).
- [ ] Unit tests: controller/layout/hit-test/ASS snapshots, config parse/comments, CLI parse,
      clock format, key mapping.
- [ ] Integration tests: `vo=null`/`ao=null` CLI runs; generated media; exit codes; overlay command
      accepted; track switch; subtitle add; missing file.
- [ ] `flake.nix` package + devShell builds a Nix binary with `libmpv` runtime dependency;
      `nix build` green on x86_64-linux.

**M1 exit criteria:** on niri, `blood-mp film.mkv` plays with a working Blood controller
(mouse + keyboard), playlist, subtitles/audio tracks, config persistence, and tests/CI pass.
Documented as "v0.1.0 — usable".

---

## M2 — Real player / nice UX

- [ ] Playlist panel: add/remove/reorder/play-now; open dialog or path/file-browser UI (mpv
      drag-drop + typed path; decide); recent files.
- [ ] Chapters menu; A-B loop; speed menu; loop modes; screenshot; watch-later/resume.
- [ ] Subtitle UX: load external file, offset adjust, subtitle search in current file, dual
      subtitles (primary + secondary; mpv `secondary-sub-*`) — differentiator.
- [ ] Streaming: open URL, HLS/DASH via mpv, cache/buffer indicator, network section in settings;
      no credential logging.
- [ ] Look/settings menu with live reload when editing `config.conf`; multiple built-in looks.
- [ ] Drag-and-drop files onto window (mpv `drop` properties or window events).
- [ ] NixOS + Home Manager modules, desktop file, icons, MIME associations, default flags.
- [ ] Tanjun Desktop integration: launch/ipc group; optional palette/font sync.
- [ ] MPRIS/D-Bus media controls (`playerctl` compatibility) if feasible in Blood.
- [ ] Benchmarks vs mpv: start, memory, CPU, dropped frames, controller hidden/visible; record in
      `bench/` and README.
- [ ] Crash/exit-path tests (kill, SIGINT/SIGTERM, missing libmpv, file disappearance, corrupt
      file) and headless compositor CI job.

---

## M3 — Release engineering

- [ ] Versioning/changelog; sign/tag `v0.1.0`; release build artifacts (Nix first, then Linux
      tarball/AppImage with bundled libmpv if feasible).
- [ ] CI: Linux unit + integration + Nix build; macOS later; Blood toolchain pinned; dependency
      bump checklist (mpv API, Blood version).
- [ ] Security notes: media threat model, no scripts/ytdl default, option allowlist, URL
      credential redaction.
- [ ] Docs: README user manual (keys, config, flags), troubleshooting, Nix install.

---

## M4 — Optional / later

- [ ] Embedded/custom renderer mode (Blood window + libmpv render API; revisit Blood Linux
      external-texture support / issue #420).
- [ ] Terminal-only mode (`--tui`) on same core.
- [ ] macOS arm64 + Windows x64 builds.
- [ ] Self-update, plugins/extensions, thumbnails, casting/DLNA.
- [ ] Report Blood issues found (e.g. extern/FFI edges, Nix toolchain) upstream.

---

## Immediate todo (next session)

1. Name set to `blood-mp`; confirm remote (`abeb021/blood-mp`, public, MIT) and push.
2. Install Blood **0.0.26**; create flake devShell with Blood compiler + clang/lld + libmpv.
3. Write minimal `src/mpv.blood` and `package.blood` FFI allowlist; link a hello player.
4. Run M0.3–M0.4 spikes under niri (ask before opening a window); write `docs/SPIKE.md`.
5. If overlay + input work: start M1 skeleton (`main.blood`, `controller.blood`, `player.blood`).
