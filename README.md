# blood-mp

**Blood Media Player** — a fast, native media player for Linux/Wayland built on **libmpv** and
written in **Blood**.

> Early development (version 0.1.0). Binary: `blood-mp`.

## Status

**v1 usable, in active development.** The v1 runtime, configuration, packaging and tests are in
place; hardening and audit fixes (robustness, UX polish, Nix/CI) are in progress.

What works now:

- Local files, URLs and `-` (stdin); multiple inputs form a playlist; drag-and-drop files onto
  the window.
- mpv-owned video window (native Wayland on niri/Hyprland), Blood ASS controller overlay,
  bottom-center title chip, playlist panel.
- Click on the video toggles pause; zoom via keys, Ctrl+wheel/two-finger scroll and two-finger
  touch pinch; speed, subtitle and audio hotkeys.
- Auto-hiding controls: mouse movement wakes them, `Esc`/right-click closes the panel or hides
  the controls, and the first click/wheel works even while they are hidden.
- Audio-only files still get a window (`force-window=yes`).
- In-window error pill plus stderr messages for command/playback failures; failed playlist
  entries are skipped when a later entry can play.
- `config.conf` keys `ui-scale`, `ui-accent`, `ui-hide-delay`, `ui-fade` (0 disables fading),
  `ui-font`; `mpv.conf` is parsed/validated by blood-mp and applied between player defaults and
  CLI options (CLI wins; profiles/sections are ignored). `input.conf` is not loaded.
- Nix package, dev shell, NixOS/Home Manager modules, desktop entry/icon; 139 Blood tests.

Read first:

- [`docs/RESEARCH.md`](docs/RESEARCH.md) — architecture decision, requirements, risks
- [`docs/PLAN.md`](docs/PLAN.md) — milestones, completed M0/M1, remaining work
- [`docs/SPIKE.md`](docs/SPIKE.md) — M0/v1 verification record: versions, findings, limits
- [`docs/SETUP.md`](docs/SETUP.md) — build, Nix modules and development setup
- [`docs/CLI.md`](docs/CLI.md) — command line and configuration reference
- [`docs/RUNTIME.md`](docs/RUNTIME.md) — player/overlay/input runtime details
- [`docs/CONTROLLER.md`](docs/CONTROLLER.md) — controller state, layout, input and ASS API
- [`docs/MPV_API.md`](docs/MPV_API.md) — direct libmpv FFI binding API

## What it is

A libmpv front-end that keeps mpv's playback engine (formats, codecs, hardware decode, GPU
rendering, subtitles, audio, network streams) and replaces its interface with a controller
written in Blood:

- **v1:** mpv owns the video window (native Wayland on niri/Hyprland); Blood draws the
  controller and menus as an ASS overlay via `osd-overlay`, and handles mouse/keyboard input
  through mpv input sections and client messages.
- **Zero external Blood dependencies:** our own minimal direct libmpv FFI in `src/mpv.blood`
  (`extern` declarations + `Link { libs: ["mpv"] }`), no C bridge, no C headers copied.
- **NixOS/Nix first-class:** flake package, dev shell, desktop entry/icon, and NixOS/Home
  Manager modules (`nixosModules.default`, `homeManagerModules.default`); the Nix build only
  needs the Blood toolchain/clang/lld and `libmpv` (linked from `mpv-unwrapped`) at link/runtime.
- **Tanjun integration later:** IPC/launch from Tanjun Desktop; optional shared theming.
- **No custom codecs:** libmpv/FFmpeg does decoding and output.

## Stack

| Piece | Choice |
| --- | --- |
| Language | Blood 0.0.26 (pinned) |
| Playback | libmpv 2.x (local mpv 0.42.0 / client API 2.6; CI libmpv 0.37), **own direct FFI bindings** in `src/mpv.blood` |
| External Blood deps | **none** (only Blood std) |
| C bridge | **none**; `package.blood` declares exact `mpv_*` symbols, links `-lmpv` |
| Video output (v1) | mpv's own window (`vo=gpu-next`, native Wayland, `hwdec=auto-safe`) |
| UI (v1) | ASS overlay rendered by mpv/libass (`osd-overlay`), layout/draw/hit-test in pure Blood |
| Input | mpv input sections (`define-section`, `script-binding <client>/...`) → client messages |
| Packaging | Nix flake + dev shell, NixOS/Home Manager modules, desktop entry/icon; Linux tarball/AppImage later |
| License | MIT |

## Build / Development

Requires Blood 0.0.26, clang/lld and libmpv (no C headers, no C bridge, no external Blood deps).
The easiest setup is the Nix flake; see [`docs/SETUP.md`](docs/SETUP.md) for distro packages and
manual toolchain setup.

```sh
nix develop            # Blood 0.0.26 + clang/lld + libmpv + ffmpeg
blood check && blood lint && blood test
blood build -o build/blood-mp

nix build              # -> result/bin/blood-mp (RPATH to libmpv.so.2) + desktop entry/icon
./result/bin/blood-mp
```

The Nix package links `mpv-unwrapped` so only libmpv (not mpv's script/yt-dlp wrapper) is in the
runtime closure (~717 MiB on x86_64-linux).

On NixOS or Home Manager, import `nixosModules.default` or `homeManagerModules.default` and set
`programs.blood-mp.enable = true`; see [`docs/SETUP.md`](docs/SETUP.md) for snippets, MIME
defaults and desktop integration. Home Manager associations are opt-in
(`programs.blood-mp.defaultForVideo` defaults to `false`; enabling it requires an already
enabled `xdg.mimeApps` and makes Home Manager own `mimeapps.list`). The NixOS module's
`defaultForVideo` defaults to `true` and only sets system-level defaults when
`xdg.mime.enable` is on. An existing unmanaged `~/.config/mimeapps.list` is not merged with
Home Manager's file (Home Manager backs it up as `mimeapps.list.hm-bak`); declare your other
associations under `xdg.mimeApps`.

### Fast development loop (no Nix rebuild per change)

```sh
scripts/dev build            # blood check + blood build -> build/blood-mp
scripts/dev test             # blood check + lint + tests
scripts/dev run film.mkv     # build and run
scripts/dev install-desktop  # user-level blood-mp-dev.desktop + icon pointing at build/blood-mp
scripts/dev uninstall-desktop
```

`scripts/dev` enters the flake dev shell only for the toolchain when needed; it never runs
`nix build` or `home-manager switch`. The dev desktop entry uses the `blood-mp-dev.desktop` ID
(so it does not shadow the packaged `blood-mp.desktop`) and quotes checkout paths with spaces.
For Home Manager, `programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";`
installs a `blood-mp-dev` **command** (not a desktop entry); use `scripts/dev install-desktop`
for a launcher.

## Controls

| Key / mouse | Action |
| --- | --- |
| `Space` / `k` | Play or pause |
| Click on the video | Play or pause (a second finger cancels the tap on touchscreens) |
| `←` / `→` | Seek 5 s back or forward |
| `Home` / `End` | Jump to start or end |
| `↑` / `↓` | Volume +5% / -5% |
| `m` | Mute |
| `f` / `F11` | Fullscreen |
| `[` / `]` | Speed -0.1x / +0.1x |
| `+` / `=` (or keypad `+`) | Zoom in 10% (video-zoom +0.1) |
| `-` / `_` (or keypad `-`) | Zoom out 10% |
| `z` | Reset zoom to 100% |
| `Ctrl` + mouse wheel / two-finger scroll | Zoom in / out |
| Two-finger pinch on a touchscreen | Zoom in / out |
| `v` | Subtitles on/off |
| `j` | Next subtitle track |
| `a` | Next audio track |
| `n` / `p` or `>` / `<` | Next / previous playlist entry |
| `Tab` / `l` | Open or close the playlist panel |
| `Esc` or right click | Close the panel, otherwise hide the controls |
| `s` | Screenshot (mpv default) |
| `q` | Quit |
| Drag seek circle / volume knob | Seek / set volume, committed on release |
| Double click | Fullscreen |
| Mouse wheel over the bar, mute button or volume slider | Volume +5% / -5% (other regions ignore wheel) |
| Drop files on the window | Replace the playlist (multiple files form a playlist) |

The media title is shown in a bottom-center chip above the bar (truncated to fit; centered in
the area left of an open playlist panel). Playlist panel rows can be clicked to play an entry;
the panel follows the current entry and shows up to 8 rows (no independent scroll or keyboard
row navigation yet). Uppercase/Shift aliases are bound for most letter shortcuts; see
[`docs/RUNTIME.md`](docs/RUNTIME.md).

## Configuration

Config directory: `$XDG_CONFIG_HOME/blood-mp` (default `~/.config/blood-mp`); override with
`--config-dir <DIR>` or disable config files with `--no-config`.

`config.conf` is a `key=value` file. Supported keys:

| Key | Meaning |
| --- | --- |
| `ui-scale` | UI scale multiplier (clamped 0.5–3.0) |
| `ui-accent` | Accent color, `RRGGBB` or `AARRGGBB` (alpha is ignored) |
| `ui-hide-delay` | Seconds without activity before controls hide (0–3600) |
| `ui-fade` | Fade seconds (0–10; `0` disables fade animation) |
| `ui-font` | Body font family (non-empty) |

Unknown keys are ignored by the player (the parser keeps generic `key=value` entries, and the
comments-preserving save API exists as a library helper). `mpv.conf` in the same directory is
parsed and validated by blood-mp and applied between the built-in player defaults and CLI
options (CLI options win; profiles/sections are ignored). `input.conf` is not loaded — blood-mp
uses its own input sections. See [`docs/CLI.md`](docs/CLI.md) for details.

## Docs

- [Setup and building](docs/SETUP.md)
- [CLI and configuration](docs/CLI.md)
- [Runtime](docs/RUNTIME.md)
- [Controller API](docs/CONTROLLER.md)
- [libmpv binding API](docs/MPV_API.md)
- [Research](docs/RESEARCH.md)
- [Plan](docs/PLAN.md)
- [M0/v1 spike record](docs/SPIKE.md)
- [Agent notes](AGENTS.md)

## License

[MIT](LICENSE) for this repository's code. libmpv, FFmpeg and other runtime libraries carry
their own licenses (LGPL/GPL depending on the build); blood-mp links them dynamically and does
not vendor them, so Nix/your distribution handles them as separate packages.
