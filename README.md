# blood-mp

**Blood Media Player** — a fast, native media player for Linux/Wayland built on **libmpv** and
written in **Blood**.

> Early development. Binary: `blood-mp`.

## Status

**Research complete; implementation in progress.** Start with:

- [`docs/RESEARCH.md`](docs/RESEARCH.md) — architecture decision, requirements, risks
- [`docs/PLAN.md`](docs/PLAN.md) — milestones, spike checklist and task backlog
- [`docs/SETUP.md`](docs/SETUP.md) — build and development setup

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
  needs the Blood toolchain/clang/lld and `libmpv` at link/runtime.
- **Tanjun integration later:** IPC/launch from Tanjun Desktop; optional shared theming.
- **No custom codecs:** libmpv/FFmpeg does decoding and output.

## Planned stack

| Piece | Choice |
| --- | --- |
| Language | Blood 0.0.26 (pinned) |
| Playback | libmpv 2.x (local mpv 0.42.0 / client API 2.6), **own direct FFI bindings** in `src/mpv.blood` |
| External Blood deps | **none** (only Blood std) |
| C bridge | **none**; `package.blood` declares exact `mpv_*` symbols, links `-lmpv` |
| Video output (v1) | mpv's own window (`vo=gpu-next`, native Wayland, `hwdec=auto-safe`) |
| UI (v1) | ASS overlay rendered by mpv/libass (`osd-overlay`), layout/draw/hit-test in pure Blood |
| Input | mpv input sections (`define-section`, `script-binding <client>/...`) → client messages |
| Packaging | Nix flake + dev shell, NixOS/Home Manager modules, desktop entry/icon; Linux tarball/AppImage later |
| License | MIT |

## Near-term first step

Run the M0 spike in [`docs/PLAN.md`](docs/PLAN.md): write the minimal `src/mpv.blood` binding
layer, link against the installed mpv 0.42.0, open a video in mpv's own Wayland window, draw an
ASS overlay, and receive a mouse click from an mpv input section. Everything else depends on
that working under niri.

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

On NixOS or Home Manager, import `nixosModules.default` or `homeManagerModules.default` and set
`programs.blood-mp.enable = true`; see [`docs/SETUP.md`](docs/SETUP.md) for snippets, MIME
defaults and desktop integration.

### Fast development loop (no Nix rebuild per change)

```sh
scripts/dev build            # blood check + blood build -> build/blood-mp
scripts/dev test             # blood check + lint + tests
scripts/dev run film.mkv     # build and run
scripts/dev install-desktop  # user desktop entry + icon pointing at build/blood-mp
```

`scripts/dev` enters the flake dev shell only for the toolchain when needed; it never runs
`nix build` or `home-manager switch`. For a launcher/desktop entry, set Home Manager
`programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";` once and run
`blood-mp-dev` afterwards.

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
| Mouse wheel on the bar | Volume |
| Drop files on the window | Replace the playlist (multiple files form a playlist; Shift+drop appends where mpv supports it) |

## Docs

- [Setup and building](docs/SETUP.md)
- [Research](docs/RESEARCH.md)
- [Plan](docs/PLAN.md)
- [Agent notes](AGENTS.md)

## License

[MIT](LICENSE) for this repository's code. libmpv, FFmpeg and other runtime libraries carry
their own licenses (LGPL/GPL depending on the build); Nix handles them dynamically.
