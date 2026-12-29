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
- **NixOS/Nix first-class:** flake package and dev shell from the start; the Nix build only
  needs the Blood toolchain/clang/lld and `libmpv` at link/runtime. NixOS/Home Manager modules
  are planned.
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
| Packaging | Nix flake + dev shell, later NixOS/Home Manager modules, Linux tarball/AppImage |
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

nix build              # -> result/bin/blood-mp (RPATH to libmpv.so.2)
./result/bin/blood-mp
```

## Docs

- [Setup and building](docs/SETUP.md)
- [Research](docs/RESEARCH.md)
- [Plan](docs/PLAN.md)
- [Agent notes](AGENTS.md)

## License

[MIT](LICENSE) for this repository's code. libmpv, FFmpeg and other runtime libraries carry
their own licenses (LGPL/GPL depending on the build); Nix handles them dynamically.
