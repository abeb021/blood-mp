# Changelog

All notable changes to blood-mp are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

Nothing yet.

## [0.1.0] - 2026-12-29

Initial release: a native Linux/Wayland media player written in Blood 0.0.26 on top of libmpv.

### Added

- Direct libmpv FFI binding in `src/mpv.blood` (explicit symbol allowlist, `Link { libs: ["mpv"] }`,
  typed events); no C bridge, no copied headers and no external Blood dependencies. Supports
  libmpv 0.37–0.42 (client API 2.x), including both the 5-argument (0.37–0.39) and 7-argument
  (0.40+) key-binding client messages.
- mpv-owned video window (native Wayland on niri/Hyprland, `vo=gpu-next`, `hwdec=auto-safe`,
  `force-window=yes` for audio-only files) with a Blood-generated ASS controller overlay:
  bottom control bar, clickable seek/volume controls, auto-hide/fade, bottom-center title chip,
  playlist panel, tooltips/badges and an in-window error pill.
- Playback of local files, URLs and stdin (`-`); multiple inputs form a playlist; files can be
  dropped onto the window; failed playlist entries are skipped when a later entry can play.
- Controls: play/pause (`Space`/`k` or click on the video), seek, volume/mute, speed, fullscreen,
  subtitles/audio track cycling, screenshot, playlist next/previous, drag seek/volume knobs,
  double-click fullscreen.
- Zoom: keyboard `+`/`-`/`z`, Ctrl+wheel and two-finger scroll, and two-finger touch pinch.
- CLI: `--help`, `--version`, `--config-dir`, `--no-config`, `--`, mpv-style option pass-through
  and exit codes `0` (ok/help/version), `1` (playback/libmpv failure) and `2` (CLI/config error).
- Configuration: `config.conf` keys `ui-scale`, `ui-accent`, `ui-hide-delay`, `ui-fade`
  (`0` disables fading) and `ui-font`; validated `mpv.conf` applied between built-in player
  defaults and CLI options (CLI wins; profiles/sections ignored); `input.conf` is never loaded.
- Packaging and distribution: desktop entry and scalable icon; Nix flake package and dev shell;
  NixOS and Home Manager modules with MIME associations; release tarball, self-contained
  AppImage, `SHA256SUMS`, `install.sh` installer and a tag-driven release workflow.
- 139 Blood tests covering CLI, config, controller/layout/hit-testing, ASS output, overlay,
  player and libmpv FFI; CI runs Linux checks/tests/headless smoke tests and a Nix flake/build job.

### Changed

- Hardened runtime: `mpv.conf` parser/validator, accumulating list options, capped metadata and
  config reads, error surfacing through stderr plus the controller error pill, and reliable
  control visibility (mouse movement wakes controls, `Esc`/right-click hides them, first
  click/wheel works while hidden).
- Controller and overlay polish: pointer-following seek knob dragging with an expanded hit area,
  safer layout/truncation, dirty-gated overlay redraws, throttled time updates and idle waits.
- Nix package links `mpv-unwrapped` (no yt-dlp/script wrapper), uses `autoPatchelfHook` for
  `libmpv.so.2`, runs lint/tests in `checkPhase` through the RPATH-injecting compiler wrapper,
  and builds natively for x86_64-linux/aarch64-linux.

### Fixed

- Compatibility with libmpv 0.37–0.42: removed the mpv 0.42-only `input-builtin-drag-and-drop`
  option and handle old/new key-binding client message shapes.
- Playlist continuation after failed entries, zoom/touch handling, drag-and-drop defaults,
  seek-knob hit testing, fade-related visibility edge cases and error-pill state updates.
- Nix/CI packaging fixes, MIME module defaults (Home Manager `defaultForVideo` opt-in, NixOS
  default gated on `xdg.mime.enable`) and dev desktop entry path quoting.

### Security

- Security denylist rejects dangerous CLI and `mpv.conf` options (`run`, `script*`, `input-ipc*`,
  `log-file`, `config`, `load-*`, `ytdl*`, `input-conf*`, `tls-verify`), including aliases,
  list-action suffixes and `no-` forms.
- Safe libmpv defaults: `config=no`, `load-scripts=no`, `ytdl=no`; `input.conf` is not loaded and
  unsafe `mpv.conf` files are ignored with a warning.

### Notes

- Linux x86_64 release tarballs require a system `libmpv.so.2` at runtime; the AppImage bundles
  libmpv and its non-glibc dependencies. NixOS/Home Manager users should use the flake package.

[0.1.0]: https://github.com/abeb021/blood-mp/releases/tag/v0.1.0
