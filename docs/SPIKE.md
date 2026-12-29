# M0 / v1 verification record (spike)

Date: 2026-12-29

This is the concise record of the M0 architecture spike and the v1 verification state required by
[`PLAN.md`](PLAN.md). The architecture is documented in [`RESEARCH.md`](RESEARCH.md); runtime
details in [`RUNTIME.md`](RUNTIME.md) and the binding API in [`MPV_API.md`](MPV_API.md).

## Versions and environment

| Item | Value |
| --- | --- |
| Blood toolchain | 0.0.26 (pinned in `workspace.blood`) |
| Local mpv / libmpv | mpv 0.42.0, client API 2.6.0 |
| CI libmpv | Ubuntu 24.04 `libmpv-dev` (libmpv 0.37, client API 2.x) |
| Supported libmpv | 0.37+ / client API 2.x; input decoding handles both 5-arg `key-binding` messages (0.37–0.39) and 7-arg messages (0.40+) |
| Session | NixOS, Wayland (niri); Hyprland is the other target |
| Build | pure Blood + direct libmpv FFI, no C bridge/headers, no external Blood deps |

## What was spiked

1. **Own direct libmpv FFI** (`src/mpv.blood`): `extern service` declarations, an explicit
   `package.blood` symbol allowlist and `Link { libs: ["mpv"] }`. No C sources, no copied
   `mpv/*.h`, no external Blood packages; raw pointers stay inside `src/mpv.blood`.
2. **mpv-owned window:** open a real video in mpv's own Wayland window (`vo=gpu-next`,
   `hwdec=auto-safe`, `wayland-app-id=blood-mp`, `osc=no`). Audio-only files also get a window
   (`force-window=yes`).
3. **ASS overlay via `osd-overlay`:** Blood generates ASS event payloads (controller bar, title
   chip, playlist panel, tooltips, badges, error pill); `mpv_command_node` sends them with
   `format=ass-events`, change-gated by the overlay layer.
4. **Input sections and client messages:** `define-section ... force`,
   `enable-section`, `script-binding <client>/...`; mpv sends `key-binding` client messages
   decoded into typed key events, and observed properties (`mouse-pos`, `osd-dimensions`,
   `playlist`, playback state, touch points) drive the pure controller.
5. **Pure controller + integration:** `controller`/`look`/`ass` stay mpv-free and unit-tested;
   `player`/`overlay`/`input`/`main` wire them to libmpv; CLI/config (`cli.blood`, `config.blood`)
   handle arguments and `config.conf`.
6. **Nix + desktop:** package, dev shell, NixOS/Home Manager modules, desktop entry and icon;
   package links `mpv-unwrapped` (closure ~717 MiB instead of the ~964 MiB `mpv` wrapper with
   yt-dlp/scripts).

## Findings

- The architecture works on Wayland/niri: the mpv window, ASS controller overlay, keyboard/mouse
  bindings, playlist panel, drag-and-drop and audio-only window are usable.
- Automated verification is headless (`vo=null`, `ao=null`, generated `av://lavfi` media and
  synthetic/real input events); `blood check` and `blood lint` are clean and **112 Blood tests
  pass** (`src/*_tests.blood`, including libmpv FFI, overlay, player and controller tests).
- `mpv.conf` is parsed/validated by blood-mp and applied between player defaults and CLI options
  so CLI options win; profiles/sections are ignored; `input.conf` is not loaded.
- Failed playlist entries skip to remaining valid entries; mouse movement wakes hidden controls;
  `Esc`/right-click hide takes effect; first click/wheel works while hidden; command/playback
  failures surface in the in-window error pill and on stderr.
- `ui-fade=0` disables fade animation; metadata and config reads are capped.

## Known limits

- UI is ASS-only: rich primitives are limited to ASS vector/text; text widths are estimated
  (libass measures only while drawing). The measurement helper exists but layout does not use
  live `compute_bounds` results.
- Touch pinch zoom uses mpv's `touch-pos` properties and works on touchscreens; **touchpad pinch
  is not exposed by mpv** (Ctrl+wheel / two-finger scroll drives zoom instead).
- `input.conf` is not loaded, and the player's forced input sections override mpv's default
  bindings for the keys it binds. `mpv.conf` profiles/sections are ignored.
- Playlist panel rows are click-only (no independent scroll or keyboard row navigation yet);
  tracks/chapters/settings menus are not implemented as menus (hotkeys cover subtitles/audio
  cycling and speed).
- No config save/settings UI or live config reload yet (`Config.set_key`/save exist as library
  helpers).
- aarch64-linux is supported by the flake/package definition but local/CI verification is
  x86_64-linux; Nix package builds assert native (non-cross) builds.
