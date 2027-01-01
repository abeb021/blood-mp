# blood-mp

**Blood Media Player** — a fast, tiny native media player for Linux, macOS and Windows written
in **Blood**, with playback powered by **mpv/libmpv** (with **FFmpeg** codecs and **libass**
subtitle rendering). One ~0.68 MB binary, one process. Linux defaults to the faster, leaner Wayland/OpenGL GPU path with `cscale=bilinear` and Wayland internal vsync off.

> **v0.2.0** · Releases for Linux x86_64, macOS arm64 and Windows x86_64 · Nix flake and modules · MIT

## Performance

Measured on real 1080p60 H.264/AAC video (the 41 s launch master, 139.6 MB) in an isolated
headless Xvfb X11 session with VAAPI decode; 3 alternating runs, medians. Both are full
players: `mpv` 0.42.0 runs with its default OSC/scripts frontend, and blood-mp runs its Blood
ASS controller overlay and event loop on the same libmpv/FFmpeg/libass engine. Methodology
and caveats: [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md).

| Metric | blood-mp 0.2.0+ | mpv 0.42.0 default | Change vs mpv |
|---|---:|---:|---:|
| Startup to first frame | 103.2 ms | 117.3 ms | −14.1 ms (faster) |
| Idle PSS (10 s window) | 51.9 MB | 52.3 MB | −0.4 MB |
| Idle RSS (10 s window) | 75.7 MB | 76.6 MB | −0.9 MB |
| Idle CPU, one core, 10 s window | 0.00% (<0.1%) | 0.00% (<0.1%) | same (<0.1%) |
| Playing PSS, 1080p60 (median) | 122.4 MB | 125.6 MB | −3.2 MB |
| Playing PSS, 1080p60 (peak) | 128.5 MB | 132.2 MB | −3.7 MB |
| Playing RSS (median) | 149.0 MB | 153.0 MB | −4.0 MB |
| Playing CPU, one core | 165.6% | 155.2% | +10.4 pp (host noise) |
| Video frames dropped (10 s) | 0 | 0 | same |
| Decoder frames dropped (10 s) | 0 | 0 | same |
| Estimated video FPS | 60.0 | 60.0 | same |
| Processes | 1 | 1 | same |
| Frontend binary | 704,408 bytes (687.9 KiB) | — | −46.2% vs previous 1,309,064 B build |

> **103 ms to first frame · 52 MB idle · <0.1% idle CPU · 122 MB playing 1080p60 · 0 dropped frames · 1 process · 688 KB binary.**
> A native media player written in Blood, with its controller overlay, layout and event loop live in the same single process.

Blood-mp starts faster than default `mpv`, uses less idle PSS/RSS, less playing PSS/RSS and peak
memory, keeps frame timing at parity (playing CPU varies by ±10 pp on the shared host across
captures; earlier capture 108.7% vs 106.7%), and stays in one process. The same holds on the real
Wayland/GPU path: in an isolated headless Weston GL session with the Intel GPU (`gpu-next`,
`vaapi[nv12]` direct decode), Linux's `gpu-api=opengl` + `cscale=bilinear` +
`wayland-internal-vsync=no` defaults give **123.5 ms startup vs 227.4 ms** for default `mpv`,
**56.9 MB idle PSS vs 105.6 MB**, **92.6 MB playing PSS vs 144.8 MB** and **150.7 MB RSS vs
192.3 MB**, at 60 fps / 0 dropped frames (playing CPU 14.6% vs 18.4% of one core;
`--gpu-api=vulkan`, `--cscale=...` or `mpv.conf` override the defaults). Keeping the overlay
hidden until interaction saves another ~9 MB PSS / ~11 MB RSS and ~10 pp CPU; a
`ui-visibility=always` busy-spin bug found by the experiments is fixed. Details:
[`docs/BENCHMARKS.md`](docs/BENCHMARKS.md). Passive playback does not
allocate the full-frame ASS overlay cache until the pointer, keyboard, pause or a panel asks
for the controller (saving ~15 MB RSS while watching); the controller redraw is also leaner
(2 heap allocations per main controls frame, down from 354). The release build uses `-Oz`
full LTO with blame stripping, cutting the ELF in half without hurting startup — the executable
is only ~0.7 MB, and dynamic startup is dominated by loading the shared libmpv/FFmpeg/libass
libraries. Single-host numbers on a shared Intel i5-12450H host; the table above uses X11
software video output for headless reproducibility, while the Wayland/GPU figures use the
isolated headless Weston `gpu-next` session described in
[`docs/BENCHMARKS.md`](docs/BENCHMARKS.md). Reproduce the X11 table with
`scripts/bench-video.sh` and the headless Weston Wayland/GPU path with
`scripts/bench-video-wayland.sh`.

## Screenshots

![blood-mp playing video with the auto-hiding controller, the media title between volume and time in the bottom bar and badges](docs/screenshots/main.webp)

| Dialogue study (`F4`) | Settings & themes (`F2`) |
| --- | --- |
| ![Dialogue search panel open over dual subtitles](docs/screenshots/study.webp) | ![Settings and themes panel with hierarchical Appearance, Controls and Subtitles sub-pages, sliders, segmented choices and toggle switches](docs/screenshots/settings.webp) |

![Animated demo of the controller auto-hiding and waking on pointer movement](docs/screenshots/demo.gif)

The full gallery (`main`, `playlist`, `settings`, `study`, `tracks`, `audio`, `idle` and
`demo.gif`) lives in [`docs/screenshots/`](docs/screenshots), is captured headlessly (Xvfb +
nested sway), and is also published on the landing page at
<https://abeb021.github.io/blood-mp/>. The page's `#demo` section adds an interactive browser
recreation of the Blood controller (HTML/CSS/JavaScript over three local clips: Harbor Fog,
North Station and Rain Window) and a recording of the native build; the recreation is labeled
as such, not as the native binary.

## Status

**v0.2.0 is released**; current main has **301 automated Blood tests** (v0.2.0 shipped 289; ASan/UBSan runs pass locally
on Linux) and CI covering Linux (libmpv 0.37), Nix (mpv 0.42), macOS arm64 (Homebrew mpv),
Windows x86_64 (libmpv-2.dll), a headless Wayland GUI smoke test, multi-platform release builds
and GitHub Pages deployment.

What works now:

- **Playback engine:** local files, URLs and `-` (stdin); multiple inputs form a playlist;
  drag-and-drop replaces the playlist. Audio-only inputs (including album-art-only files) get a
  real window and a compact audio card.
- **Interface:** mpv-owned video window (native Wayland on Linux/niri/Hyprland, native mpv
  windows on macOS and Windows), Blood ASS controller overlay, title filling the slot between
  volume and time in the bottom bar (centered when it fits, marquee-scrolling when too long),
  clickable bar, seek/volume drag, wheel, auto-hide/fade.
- **Settings & themes (`F2`):** a two-level panel: the root lists **Appearance** (5 built-in
  themes, visibility, UI scale, hide delay, fade), **Controls** (hide previous/next/volume) and
  **Subtitles** (size, background, dual subtitles, delay). Inside a category, numeric settings
  use a wide drag/click slider plus a clickable value pill for exact inline typing, choice
  settings use large one-click segmented buttons, and booleans use On/Off switches. `Enter`
  opens inline typing for the selected value; `Enter` saves it, `Esc` cancels. Changing UI
  scale shows a 10-second **Keep / Revert** confirmation (Enter/Right keep, Esc/Left revert;
  otherwise it auto-reverts) before writing the new scale to `config.conf`. Changes apply
  live, persist without losing comments, and external edits reload automatically (~750 ms
  poll).
- **Tracks (`F3`):** audio and subtitle tracks in one panel (tabs), an `Off` row for subtitles,
  dual subtitles via a secondary subtitle track, and CC/CC2/delay status badges.
- **Dialogue study (`F4`):** search subtitles from a sidecar (`.srt`, `.vtt`, `.ass`, `.ssa`,
  `.sub`) or live-captured embedded subtitles; search words or timestamps; jump to a line,
  replay it with a 250 ms lead-in, and loop the selected line. See [`docs/STUDY.md`](docs/STUDY.md).
- **Open prompt (`o`):** open URLs, files, folders (scanned for media in natural order) or
  M3U/M3U8 playlists with `~` expansion. `Ctrl+V` pastes clipboard text into the active field, or
  opens the prompt prefilled when no text field is focused.
- **Playlist panel (`Tab` / `l`):** click, keyboard selection (`Up`/`Down`, `PgUp`/`PgDn`,
  `Enter`) and wheel scrolling; the panel follows playback.
- **Idle, resume and compact audio:** launching with no inputs shows an idle screen with an
  Open action; local files resume from a persistent store with a prompt; compact audio mode.
- **Window title and paths:** the window title follows the current media
  (`<media-title> — blood-mp`); non-UTF-8 Linux filenames are passed to libmpv as raw bytes, and
  Windows path helpers handle drive letters, backslash paths, relative M3U entries and
  `file:///C:/` URLs.
- **MPRIS 2.2 (Linux):** exported on the session bus as `org.mpris.MediaPlayer2.blood_mp` for
  `playerctl`, media keys, status bars/lock screens, with metadata, playback status, seek,
  volume, fullscreen, loop/shuffle, `OpenUri`, `Quit`, and ScreenSaver inhibition while
  playing. See [`docs/MPRIS.md`](docs/MPRIS.md). macOS and Windows use mpv's native window.
- **Error surface:** in-window error pill plus stderr messages for command/playback/config
  failures; failed playlist entries are skipped when a later entry can play.
- **Configuration:** `config.conf` with the supported `ui-*` and `sub-*` keys plus `sub-*` /
  `osd-*` pass-through to mpv; validated `mpv.conf` applied between player defaults and CLI
  options (CLI wins; profiles/sections ignored); `input.conf` is never loaded; paths follow XDG
  on Linux, Application Support on macOS and AppData on Windows.
- **Packaging and site:** Nix package, dev shell, NixOS/Home Manager modules (including
  `devBinary` for running a checkout build without switching), desktop entry/icon, Linux x86_64
  tarball and self-contained AppImage, macOS arm64 tarball, Windows x86_64 zip with bundled
  `libmpv-2.dll`, `install.sh`, combined `SHA256SUMS`, tag-driven multi-platform release
  workflow, and a static GitHub Pages landing page.

Read first:

- [`docs/RESEARCH.md`](docs/RESEARCH.md) — architecture decision, requirements, risks
- [`docs/PLAN.md`](docs/PLAN.md) — milestones, completed v0.1 scope, remaining work
- [`docs/SPIKE.md`](docs/SPIKE.md) — M0/v0.1 verification record: versions, findings, limits
- [`docs/SETUP.md`](docs/SETUP.md) — build, Nix modules, verification tooling and development setup
- [`docs/CLI.md`](docs/CLI.md) — command line and configuration reference
- [`docs/RUNTIME.md`](docs/RUNTIME.md) — player/overlay/input/runtime details
- [`docs/CONTROLLER.md`](docs/CONTROLLER.md) — controller state, layout, input and ASS API
- [`docs/STUDY.md`](docs/STUDY.md) — dialogue study, subtitles and dual subtitles
- [`docs/MPRIS.md`](docs/MPRIS.md) — MPRIS 2.2 and media-key integration
- [`docs/MPV_API.md`](docs/MPV_API.md) — direct libmpv FFI binding API
- [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md) — real-video playback benchmark and headless startup comparison
- [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md) — format/input compatibility matrix

## What it is

A front-end built on **mpv/libmpv** that keeps the proven playback engine — FFmpeg for codecs,
containers and filtering, libass for subtitle shaping/rendering, and mpv's `gpu-next` output
for GPU video rendering — and replaces mpv's interface with a controller written in Blood:

- **v1 architecture:** mpv owns the video window (native Wayland on Linux/niri/Hyprland; native
  mpv windows on macOS and Windows); Blood draws the controller, panels and overlays as ASS via
  `osd-overlay`, and handles mouse/keyboard input through mpv input sections and client
  messages. Blood does not implement decoders or a video renderer.
- **Zero external Blood dependencies:** our own minimal direct libmpv FFI in `src/mpv.blood`
  (`extern` declarations + `Link { libs: ["mpv"] }`), no C bridge, no C headers copied, no
  external Blood packages.
- **Pure Blood controller and features:** controller/layout/ASS, themes, playlist/path/resume
  library, subtitle study, and MPRIS/D-Bus are plain Blood modules testable without a display;
  MPRIS uses Blood's standard sockets/poll support rather than a new C dependency.
- **NixOS/Nix first-class:** flake package, dev shell, desktop entry/icon, and NixOS/Home
  Manager modules (`nixosModules.default`, `homeManagerModules.default`); the Nix build only
  needs the Blood toolchain/clang/lld and `libmpv` (linked from `mpv-unwrapped`) at link/runtime.
- **Native macOS and Windows builds:** platform config/resume paths, default fonts and path
  helpers; macOS links Homebrew libmpv and Windows uses an import library with a bundled
  `libmpv-2.dll`. CI builds and tests both platforms.
- **No custom codecs:** FFmpeg/libmpv handles decoding, demuxing, subtitles and output.

## Stack

| Piece | Choice |
| --- | --- |
| Language | Blood 0.0.26 (pinned) |
| Playback engine | **mpv/libmpv + FFmpeg + libass**: libmpv 2.x (local mpv 0.42.0 / client API 2.6; CI Linux libmpv 0.37, macOS Homebrew mpv, Windows bundled `libmpv-2.dll`), **own direct FFI bindings** in `src/mpv.blood` |
| External Blood deps | **none** (only Blood std) |
| C bridge | **none**; `package.blood` declares an exact `mpv_*` symbol allowlist and platform link settings (`-lmpv` on Linux, Homebrew rpath on macOS, `vendor/mpv` import library on Windows) |
| Video output (v1) | mpv's own window (`vo=gpu-next`, native Wayland on Linux, native window on macOS/Windows, `hwdec=auto-safe`, `force-window=yes`) |
| UI (v1) | ASS overlay rendered by mpv/libass (`osd-overlay`), layout/draw/hit-test in pure Blood |
| Input | mpv input sections (`define-section`, `script-binding <client>/...`) → client messages; a text section while typing in prompts/study |
| MPRIS | Pure-Blood D-Bus wire protocol + session-bus client in `src/mpris.blood` over Blood std sockets/poll (Linux only; no new FFI symbols) |
| Packaging | Nix flake + dev shell, NixOS/Home Manager modules, desktop entry/icon; Linux x86_64 tarball and AppImage, macOS arm64 tarball, Windows x86_64 zip with `libmpv-2.dll`, combined `SHA256SUMS`, `install.sh`, tag-driven multi-platform release workflow |
| Website | Static HTML/CSS site in `site/` deployed by GitHub Pages workflow (no external assets or build step) |
| License | MIT (runtime libraries linked dynamically under their own licenses) |

## Build / Development

Requires Blood 0.0.26, clang/lld and libmpv (no C headers, no C bridge, no external Blood deps).
On Linux the easiest setup is the Nix flake; on macOS install mpv with Homebrew
(`brew install mpv`); on Windows place `libmpv-2.dll` and its import library in `vendor/mpv`.
See [`docs/SETUP.md`](docs/SETUP.md) for platform packages and manual toolchain setup.

```sh
nix develop            # Blood 0.0.26 + clang/lld + libmpv + ffmpeg
blood check && blood lint && blood test   # 301 tests
scripts/dev build     # optimized release build -> build/blood-mp (~0.68 MB)
# or: blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp

nix build              # -> result/bin/blood-mp (RPATH to libmpv.so.2) + desktop entry/icon
./result/bin/blood-mp
```

The Nix package links `mpv-unwrapped` so only libmpv (not mpv's script/yt-dlp wrapper) is in the
runtime closure (~717 MiB on x86_64-linux). Nix package builds are native-only (`x86_64-linux`
and `aarch64-linux` are declared; CI verifies x86_64-linux). macOS arm64 and Windows x86_64 are
built from source with the pinned Blood toolchain; see [`docs/SETUP.md`](docs/SETUP.md).

On NixOS or Home Manager, import `nixosModules.default` or `homeManagerModules.default` and set
`programs.blood-mp.enable = true`; see [`docs/SETUP.md`](docs/SETUP.md) for snippets, MIME
defaults and desktop integration. Home Manager associations are opt-in
(`programs.blood-mp.defaultForVideo` defaults to `false`; enabling it requires an already
enabled `xdg.mimeApps`, registers the video types as defaults and added associations with
`lib.mkDefault`, and makes Home Manager own `mimeapps.list`). The NixOS module's
`defaultForVideo` defaults to `true` and only sets system-level defaults when
`xdg.mime.enable` is on. An existing unmanaged `~/.config/mimeapps.list` is not merged with
Home Manager's file (Home Manager backs it up as `mimeapps.list.hm-bak`); declare your other
associations under `xdg.mimeApps`.

Both modules accept `programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";`.
When set, the `blood-mp` command and `blood-mp.desktop` entry (launchers, file handlers and MIME
associations) execute the checkout binary directly; `scripts/dev build` updates them without a
Home Manager or NixOS switch. `blood-mp-dev` stays available as an alias.

### Fast development loop (no Nix rebuild per change)

```sh
scripts/dev build            # blood check + optimized release build -> build/blood-mp
scripts/dev test             # blood check + lint + tests (301)
scripts/dev run film.mkv     # build and run
scripts/dev install-desktop  # user-level blood-mp-dev.desktop + icon pointing at build/blood-mp
scripts/dev uninstall-desktop
```

`scripts/dev` enters the flake dev shell only for the toolchain when needed; it never runs
`nix build` or `home-manager switch`. On non-Nix systems, `scripts/dev install-desktop` writes a
user-level `blood-mp-dev.desktop` launcher (so it does not shadow a packaged `blood-mp.desktop`)
and quotes checkout paths with spaces. On NixOS or Home Manager, set
`programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";` instead: the normal
`blood-mp` command, launcher and file associations execute the checkout binary directly, and
`blood-mp-dev` remains as an alias. `scripts/dev build` updates both without switching.

## Install

### Nix

```sh
nix run github:abeb021/blood-mp
```

Or add the flake and enable the NixOS / Home Manager module (full snippets and MIME notes in
[`docs/SETUP.md`](docs/SETUP.md)):

```nix
# NixOS
programs.blood-mp.enable = true;          # defaultForVideo defaults to true
# programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";
# Home Manager
programs.blood-mp.enable = true;          # defaultForVideo opt-in (default false)
# programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";
```

### Release artifacts for Linux, macOS and Windows

Release artifacts are attached to
[GitHub Releases](https://github.com/abeb021/blood-mp/releases):

- `blood-mp-<version>-x86_64-linux.tar.gz` — Linux binary plus desktop entry, icon and docs.
  **Requires a system `libmpv.so.2`** (0.37+) at runtime.
- `blood-mp-<version>-x86_64.AppImage` — Linux **self-contained**: bundles libmpv and its
  non-glibc shared-library dependencies (still uses the system glibc). Run it directly or with
  `--appimage-extract-and-run` on systems without FUSE.
- `blood-mp-<version>-macos-arm64.tar.gz` — Apple silicon, macOS 15 or newer. Links Homebrew
  libmpv; install `mpv` first with `brew install mpv`, then run
  `./blood-mp-<version>/bin/blood-mp`.
- `blood-mp-<version>-windows-x86_64.zip` — Windows 10 or newer, x86_64. Includes
  `libmpv-2.dll` beside `blood-mp.exe`; extract and run.
- `SHA256SUMS` — checksums for all four artifacts.

The installer downloads and verifies the tarball (SHA-256) and installs under `$HOME/.local` by
default:

```sh
curl -fsSL https://raw.githubusercontent.com/abeb021/blood-mp/main/install.sh | sh
# options:
#   --version VER, --prefix DIR, --uninstall, -h/--help
#   --local-tarball PATH [--local-sha256sums PATH]   (also --file)
# environment: XDG_DATA_HOME, BLOOD_MP_BASE_URL (or BLOOD_MP_RELEASE_URL)
```

It installs `bin/blood-mp`, `share/applications/blood-mp.desktop` (with `Exec`/`TryExec` updated
for the prefix), the scalable icon and docs (`LICENSE`, `README.md`, `CHANGELOG.md`). Use
`--uninstall` with the same `--prefix`/`XDG_DATA_HOME` to remove them. For a self-contained
alternative, download the AppImage instead of the tarball.

## Controls

`input.conf` is never loaded — blood-mp uses its own input sections, so these bindings are
always the same. Uppercase/Shift aliases are bound for most letter shortcuts. Player hotkeys
that blood-mp does not rebind, such as `s` for screenshots, keep their mpv defaults.

| Context | Key / mouse | Action |
| --- | --- | --- |
| Playback | `Space` / `k` | Play or pause |
| Playback | Click on the video | Play or pause (a second finger cancels the tap on touchscreens) |
| Playback | `←` / `→` | Seek 5 s back or forward |
| Playback | `Home` / `End` | Jump to start or end |
| Playback | `n` / `p` or `>` / `<` | Next / previous playlist entry |
| Playback | `Tab` / `l` | Open or close the playlist panel (`l` toggles line loop while study is open) |
| Playback | `o` | Open prompt: file, folder, or URL |
| Playback | `Ctrl`+`V` | Paste clipboard text into the active field, or open the prompt prefilled with a copied path/URL |
| Playback | `Enter` | Contextual: submit prompt, accept resume, jump to study line, pick track, play selected playlist row, advance/toggle setting |
| Playback | `r` | Replay the selected study line/result, or the current/last subtitle line |
| Playback | `Alt`+`←` / `Alt`+`→` | Subtitle delay −0.1 s / +0.1 s |
| Playback | `Esc` or right click | Go back from a settings sub-page; otherwise close the open panel/prompt/study/settings/tracks/menu (or dismiss the resume prompt); otherwise hide the controls |
| Playback | `s` | Screenshot (mpv default) |
| Playback | `q` | Quit |
| Playback | Drop files on the window | Replace the playlist with the dropped files |
| Volume & speed | `↑` / `↓` | Volume +5% / −5% when no panel is open; navigate rows/selection inside panels |
| Volume & speed | `m` | Mute / unmute |
| Volume & speed | `f` / `F` / `F11` or double click | Toggle fullscreen |
| Volume & speed | `[` / `]` | Speed −0.1× / +0.1× |
| Picture | `+` / `=` / keypad `+` | Zoom in 10% (`video-zoom +0.1`) |
| Picture | `-` / `_` / keypad `-` | Zoom out 10% |
| Picture | `z` | Reset zoom to 100% |
| Picture | Wheel / two-finger scroll over the video | Zoom in / out smoothly (`video-zoom` ±0.15 per unit) |
| Picture | `Ctrl` + wheel / two-finger scroll | Zoom in / out (±0.15 per unit, any pointer position) |
| Picture | Two-finger pinch on a touchscreen | Zoom in / out (touchpad pinch is not exposed by mpv; two-finger scroll over the video zooms) |
| Subtitles & tracks | `v` | Subtitles on / off |
| Subtitles & tracks | `j` / `a` | Next subtitle / next audio track |
| Subtitles & tracks | `F2` | Settings & themes panel |
| Subtitles & tracks | `F3` | Audio/subtitle tracks panel |
| Subtitles & tracks | `F4` | Dialogue search / study panel |
| Playlist panel | `↑` / `↓`, `PgUp` / `PgDn`, `Enter` | Select row / page / play selected row |
| Playlist panel | Click row / wheel over panel | Play row / scroll selection |
| Settings panel | `↑` / `↓`, `→` / `Enter`, `←` / `→`, `Esc` | Select category or row / open category, enter inline edit or toggle booleans / adjust value / back. Mouse: drag or click sliders, click segmented choices, click value to type, click switches. While editing: type value, `Enter` save, `Esc` cancel |
| Tracks panel | `←` / `→` or click tabs, `↑` / `↓`, `Enter` | Switch Audio/Subtitles tab, select track, apply track (click also picks) |
| Study panel | Type, `Backspace`, `↑` / `↓`, `Enter`, `r`, `l`, `Esc` | Search, select result, jump to line and close, replay line, toggle line loop, close |
| Open prompt | Type, `Backspace`, `Enter`, `Esc` | Enter URL/path/folder/M3U (~ expanded), open, cancel |
| Resume prompt | `Enter` / click Resume, `Esc` / click Start over | Seek to saved position, or dismiss and clear the saved position |
| Mouse | Drag seek circle / volume knob | Seek / set volume, committed on release |
| Mouse | Wheel over bar, mute button or volume slider | Volume +5% / −5% (wheel elsewhere is ignored; over an open panel it scrolls the panel) |
| Mouse & touch | Click bar buttons | Play/pause, prev/next, mute, fullscreen, playlist, settings; click a panel row to activate it |

While a prompt or dialogue-search box is open, typing is routed through a dedicated mpv text
input section (letters, digits, punctuation, space, Backspace, Enter); the normal keys section is
temporarily disabled so text does not trigger playback shortcuts. See
[`docs/RUNTIME.md`](docs/RUNTIME.md) for the exact binding list.

## Panels and features

### Settings & themes (`F2`)

The settings panel is two-level so navigation stays short. `F2` opens the category list —
**Appearance** (Style, Visibility, UI scale, Hide delay, Fade), **Controls** (Hide previous,
next, volume) and **Subtitles** (Subtitle size, background, Dual subtitles, delay). Select a
category and press `→`/`Enter` (or click it) to open its sub-settings; `Esc` or the header back
button returns to the categories. Inside a sub-page `↑`/`↓` selects a row, `←`/`→`
steps it, and `Enter` edits a non-toggle value inline (or toggles a boolean). Clicking a value
or row also opens inline editing; the pill becomes a text field and the existing text input
section receives typed characters (letters/digits/punctuation, Backspace, paste). `Enter`
validates and applies (numbers clamp to their configured range, theme/visibility names are
case-insensitive), `Esc` cancels. Numeric rows show a wide slider beneath the label/value pill:
click or drag anywhere on the track to set a value (the pill previews it while dragging and
applies on release). Choice rows show all options as large segmented buttons (Style and
Visibility) for one-click selection, and booleans use On/Off switches. Footers show keycap hints
(`↑↓ Navigate`, `→ Open`, `Esc Close` at the root; `↑↓ Navigate`, `←→ Change`, `Enter Edit`/`Toggle`,
`Esc Back` in a sub-page; `Enter Save`, `Esc Cancel` while editing). Changing UI scale opens a
modal card ("Keep UI scale X?" with a 10 s countdown): click **Keep**/press Enter/Right to save,
or click **Revert**/press Esc/Left; doing nothing reverts automatically after 10 seconds.

| Row | `config.conf` key | Values |
| --- | --- | --- |
| Style | `ui-style` | `blood`, `clean`, `minimal`, `contrast`, `crimson` (palette only; layout unchanged) |
| Visibility | `ui-visibility` | `auto`, `always`, `never` |
| UI scale | `ui-scale` | 0.50–2.00, step 0.05 |
| Hide delay | `ui-hide-delay` | 0–10 s, step 0.25 (config accepts 0–3600) |
| Fade | `ui-fade` | 0–1 s, step 0.02 (config accepts 0–10; `0` disables fading) |
| Hide previous | `ui-hide-previous` | `yes` / `no` |
| Hide next | `ui-hide-next` | `yes` / `no` |
| Hide volume | `ui-hide-volume` | `yes` / `no` |
| Subtitle size | `sub-font-size` | 0–200 (`0` = Default, mpv default 38) |
| Subtitle background | `sub-background` | `yes` / `no` (background box vs outline+shadow) |
| Dual subtitles | `sub-secondary` | `yes` / `no` (secondary subtitle track via mpv `secondary-sid`) |
| Subtitle delay | `sub-delay` | −10.0…+10.0 s, step 0.1 s |

Changes apply immediately and are saved to `config.conf` through a comment-preserving editor
(`Config.set_key`); `--no-config` disables loading, reload and saving. `ui-accent` and `ui-font`
are edited in `config.conf` and picked up by live reload. A reload poll runs every ~750 ms; a
malformed edit keeps the previous config and shows an error pill until fixed.

### Tracks and dual subtitles (`F3`)

The tracks panel switches between **Audio** and **Subtitles** tabs (`←`/`→` or click). Subtitle
rows include an **Off** row when the file has subtitle tracks. Selecting a track sets mpv's
`aid`/`sid` and closes the panel. With **Dual subtitles** enabled, mpv's `secondary-sid` is set to
the first non-primary subtitle track; if no second subtitle track exists the player reports
`No second subtitle track` in the error pill. `v` toggles primary subtitles, `j` cycles subtitle
tracks, `a` cycles audio tracks. Status badges show speed, zoom, `CC` / `CC off`, `CC2` and the
subtitle delay when non-zero.

### Dialogue study (`F4`)

Press `F4` to open **Dialogue search**. For local files, blood-mp looks for a sidecar subtitle
file next to the media: exact matches first (`<stem>.srt`, `.vtt`, `.ass`, `.ssa`, `.sub`), then
qualified variants such as `<stem>.en.srt`. If no sidecar is found, subtitle lines are captured
live from mpv's `sub-text`/`sub-start`/`sub-end` as they are rendered during playback (so an
embedded subtitle must be played once to be captured). Search accepts words (all words must
match, case-insensitive) or a timestamp (`42`, `42:18`, `1:02:03`, `1:02:03.5`); up to 50 results
are shown. `Enter` jumps to the selected line and closes the panel, `r` (or the global `r`)
replays the selected/current line with a 250 ms lead-in, and `l` while study is open toggles a
line loop that re-seeks when playback drifts outside the cue. `Esc` closes. See
[`docs/STUDY.md`](docs/STUDY.md) for details and limits.

### Open prompt, folders and M3U

`o` (or the idle screen's **Open…** button, or `Ctrl+V` directly) opens a prompt accepting:

- URLs (`http://`, `https://`, `rtsp://`, `rtmp(s)://`, `ftp://`, `sftp://`, `smb://`, `file://`,
  `mms(h)://`, `magnet:?…`) passed to libmpv;
- files and folders, with leading `~` / `~/` expanded to `$HOME`; a folder is scanned for
  regular non-hidden media files directly inside it in natural sort order;
- M3U/M3U8 playlists (relative entries resolve against the playlist's directory; the loader also
  accepts `.pls` paths with the same line-based M3U parser); at most 5000 entries.

Pasted text (`Ctrl+V`) has newlines/tabs and repeated spaces collapsed, leading/trailing
whitespace trimmed, and is capped at 2048 UTF-8 bytes; mpv's clipboard bridge supplies it.
Errors such as `Not found: …`, `No media files in folder`, `No media files in playlist` or
`Cannot read playlist: …` are reported through the error pill when the controller is drawn and
via stderr. Loading a new path closes an open study panel and resets its query/loop state.

### Idle, resume and compact audio

- **Idle:** launching with no inputs (or finishing the last playlist entry) shows the centered
  idle card with a drop hint, shortcut hints and an **Open…** button; dropping files or opening
  media starts playback.
- **Resume:** playback progress for local files is stored in
  ``${XDG_STATE_HOME:-$HOME/.local/state}/blood-mp/resume.tsv` on Linux (XDG_STATE_HOME must be
  absolute; fallback `$HOME/.local/state/blood-mp/resume.tsv`), `~/Library/Application Support/blood-mp/resume.tsv`
  on macOS, and `%LOCALAPPDATA%\blood-mp\resume.tsv` on Windows. Entries are saved while playing every 5 s
  once position ≥ 5 s, and on end/exit (cleared near the end, ≥ 3 s before duration); at most 200
  entries are kept. Loading a local file with a saved position > 5 s (and > 5 s remaining, at
  least 2 s before the end) pauses playback and offers **Resume** (`Enter`/click) or **Start
  over** (`Esc`/click, which clears the saved position). URLs, stdin and pseudo-paths are not
  stored. `--no-config` does not disable the resume store.
- **Compact audio:** when the track list has no real video track (audio only, or only album art),
  the controller switches to a centered audio card with title, time, seek bar and full controls;
  `force-window=yes` keeps a real window for audio.

### MPRIS and media keys

On Linux, blood-mp exports **MPRIS 2.2** on the D-Bus session bus as
`org.mpris.MediaPlayer2.blood_mp` (object `/org/mpris/MediaPlayer2`), so `playerctl`, desktop
media keys, status bars and lock screens can drive and observe the player:

- Reads: `PlaybackStatus`, `Metadata` (`mpris:trackid`, `mpris:length`, `xesam:title`,
  `xesam:artist`, `xesam:album`, `mpris:artUrl`), `Position`, `Volume`, `Rate`, `LoopStatus`,
  `Shuffle`, capability flags, root `Identity`/`DesktopEntry`/`Fullscreen`/etc.
- Controls: `PlayPause`/`Play`/`Pause`/`Stop`/`Next`/`Previous`, `Seek`, `SetPosition`,
  `OpenUri`, `Raise`, `Quit`; writable properties `Volume`, `Rate`, `Fullscreen`, `LoopStatus`,
  `Shuffle`.
- ScreenSaver inhibition (`org.freedesktop.ScreenSaver` `Inhibit`/`UnInhibit`) is held while
  playing and released while paused/stopped.
- If no session bus is reachable, playback continues normally without MPRIS. The D-Bus wire
  implementation is pure Blood (`src/mpris.blood`). See [`docs/MPRIS.md`](docs/MPRIS.md).

### Window title and non-UTF-8 filenames

The mpv window title follows the current media title as `<media-title> — blood-mp` (control
characters replaced with spaces, source capped at 200 bytes, fallback `blood-mp`). Positional
arguments on Linux are preserved as raw bytes and passed to libmpv through
`Player.command_bytes`, so filenames that are not valid UTF-8 still play (option tokens must be
UTF-8). Windows paths are converted from UTF-16 by the runtime.

Config and resume locations by platform:

| Platform | Config | Resume positions |
| --- | --- | --- |
| Linux | `$XDG_CONFIG_HOME/blood-mp/config.conf` or `~/.config/blood-mp/config.conf` | `$XDG_STATE_HOME/blood-mp/resume.tsv` or `~/.local/state/blood-mp/resume.tsv` |
| macOS | `~/Library/Application Support/blood-mp/config.conf` | `~/Library/Application Support/blood-mp/resume.tsv` |
| Windows | `%APPDATA%\blood-mp\config.conf` | `%LOCALAPPDATA%\blood-mp\resume.tsv` |

## Configuration

Config directory: `$XDG_CONFIG_HOME/blood-mp` (default `~/.config/blood-mp`) on Linux,
`~/Library/Application Support/blood-mp` on macOS, and `%APPDATA%\blood-mp` on Windows; override
with `--config-dir <DIR>` or disable config files with `--no-config`.

`config.conf` is a `key=value` file. Supported keys:

| Key | Meaning |
| --- | --- |
| `ui-style` | Theme preset: `blood` (default), `clean`, `minimal`, `contrast`, `crimson`; palette only, layout stays fixed |
| `ui-accent` | Accent color, `RRGGBB` or `AARRGGBB` (alpha ignored); overrides the palette accent |
| `ui-scale` | UI scale multiplier (clamped 0.5–2.0) |
| `ui-hide-delay` | Seconds without activity before controls hide (0–3600) |
| `ui-fade` | Fade seconds (0–10; `0` disables fade animation) |
| `ui-font` | Body font family (non-empty; mono font stays `Noto Sans Mono`) |
| `ui-visibility` | `auto` (default; starts hidden when opening media, wakes on activity and hides after the delay), `always` (stay visible until explicitly hidden), `never` (only panels, prompts, idle screen and error pill show) |
| `ui-hide-previous` / `ui-hide-next` / `ui-hide-volume` | `yes`/`no` (default `no`) to hide those bar controls |
| `sub-font-size` | Subtitle font size 0–200 (`0` = Default) |
| `sub-background` | `yes`/`no`: background box vs outline-and-shadow |
| `sub-secondary` | `yes`/`no`: enable a secondary subtitle track (dual subtitles) |
| `sub-delay` | Subtitle delay −10…+10 s |

Any other `sub-*` or `osd-*` key is passed through to mpv as a property at startup and on live
reload (unknown mpv properties are ignored). Unknown keys outside those families are stored but
ignored by the player. `mpv.conf` in the same directory is parsed and validated by blood-mp and
applied between the built-in player defaults and CLI options (CLI options win; profiles/sections
are ignored; unsafe files are ignored with a warning). `input.conf` is never loaded.

`config.conf` edits made in an editor are picked up within ~750 ms (live reload) and the
settings panel writes back with comments/order/line endings preserved. `mpv.conf` is read at
startup only. See [`docs/CLI.md`](docs/CLI.md) for the file format, parser rules and full key
reference.

## Verification and release tooling

- **Tests:** `blood test` runs 301 colocated tests in `src/*_tests.blood` covering CLI, config,
  controller/layout/hit-testing, ASS output, themes, overlay, input decoding, player
  integration, library/M3U/resume, subtitle parsing/study, MPRIS wire protocol/dispatch (plus a
  private dbus-daemon integration test) and direct libmpv FFI. ASan/UBSan runs pass locally on
  Linux; macOS and Windows build and run the suite in CI.
- **CI (`.github/workflows/`):**
  - `ci.yml` — Linux (Ubuntu 24.04, libmpv 0.37): check, lint, tests, build, binary size budget,
    headless smoke, CLI exit codes, desktop entry/shellcheck/dev-script checks; Nix job: flake
    check, formatter check, package build (mpv 0.42) and smoke test; macOS job (macos-26 arm64,
    Homebrew mpv): check, lint, tests, build, `otool` libmpv check and smoke; Windows job
    (windows-2025 x86_64, `libmpv-2.dll`): check, lint, tests, build and smoke.
  - `gui-smoke.yml` — headless Xvfb + nested sway (libmpv 0.37, `vo=wlshm`): runs
    `scripts/gui-smoke.sh` (pixel-diff play/pause/resume, playlist toggle, audio-only window,
    clean quit, CLI exit codes) and `scripts/compat.sh`.
  - `release.yml` — tag `v*` (or manual dry run): prepares version metadata, builds, tests and
    packages Linux (tarball + AppImage), macOS arm64 and Windows x86_64 artifacts in parallel;
    verifies `install.sh`, the AppImage, the macOS tarball and the Windows zip; on a tag the
    publish job combines them with one `SHA256SUMS` and creates the GitHub release.
  - `pages.yml` — publishes `site/` to GitHub Pages (repository Settings → Pages → Source:
    **GitHub Actions**); live at <https://abeb021.github.io/blood-mp/>.
- **Scripts:** `scripts/gui-smoke.sh`, `scripts/bench.sh`, `scripts/bench-video.sh` (headless Xvfb
  X11 real-video benchmark), `scripts/bench-video-wayland.sh` (headless Weston Wayland/GPU
  `gpu-next` real-video benchmark; both accept optional startup/memory/CPU thresholds),
  `scripts/check-size.sh` (binary size budget and section report; see
  [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md)), `scripts/cli-checks.sh` (headless CLI/config path
  integration checks), `scripts/compat.sh` (see
  [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md)), `scripts/screenshots.sh` (headless
  screenshots/GIF), `scripts/release` (Linux), `scripts/release-macos.sh`,
  `scripts/release-windows.ps1`, `install.sh`.
- **Landing page:** static HTML/CSS in `site/` with local screenshots and demo media in
  `site/assets`; no external assets/fonts/analytics and no build step. Local
  progressive-enhancement scripts add the interactive controller recreation and recorded-app
  modes, install tabs, copy buttons and the screenshot lightbox; content remains readable and
  the raw clip playable with JavaScript disabled.

## Docs

- [Setup and building](docs/SETUP.md)
- [CLI and configuration](docs/CLI.md)
- [Runtime](docs/RUNTIME.md)
- [Controller API](docs/CONTROLLER.md)
- [Dialogue study & subtitles](docs/STUDY.md)
- [MPRIS integration](docs/MPRIS.md)
- [libmpv binding API](docs/MPV_API.md)
- [Benchmarks](docs/BENCHMARKS.md)
- [Compatibility](docs/COMPATIBILITY.md)
- [Research](docs/RESEARCH.md)
- [Plan](docs/PLAN.md)
- [M0/v0.1 spike record](docs/SPIKE.md)
- [Agent notes](AGENTS.md)

## License

[MIT](LICENSE) for this repository's code. The playback engine is **mpv/libmpv**, with **FFmpeg**
and **libass** (and other runtime libraries) linked dynamically and carrying their own licenses
(LGPL/GPL depending on the build); blood-mp does not vendor them, so Nix or your distribution
provides them as separate packages. blood-mp is not affiliated with the mpv, FFmpeg, libass or
Blood projects.
