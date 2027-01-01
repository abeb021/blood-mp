<div align="center">

<img src="docs/screenshots/main.webp" alt="blood-mp playing Harbor Fog with dual subtitles, status badges and the controller bar" width="880">

# blood-mp

**A fast, tiny native media player written in Blood.**<br>
Controller, settings, subtitle study, tracks and MPRIS in Blood — playback on **mpv/libmpv**, **FFmpeg** and **libass**.<br>
One 688 KiB binary. One process.

[![CI](https://github.com/abeb021/blood-mp/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/abeb021/blood-mp/actions/workflows/ci.yml)
[![GUI smoke](https://github.com/abeb021/blood-mp/actions/workflows/gui-smoke.yml/badge.svg?branch=main)](https://github.com/abeb021/blood-mp/actions/workflows/gui-smoke.yml)
[![Release](https://img.shields.io/github/v/release/abeb021/blood-mp?color=d71937)](https://github.com/abeb021/blood-mp/releases/latest)
[![License](https://img.shields.io/badge/license-MIT-d71937)](LICENSE)
[![Blood](https://img.shields.io/badge/Blood-0.0.26-d71937)](https://github.com/anomalyco/blood)
[![Platforms](https://img.shields.io/badge/platforms-Linux%20%C2%B7%20macOS%20%C2%B7%20Windows-d71937)](#install)

[**Website**](https://abeb021.github.io/blood-mp/) · [**Install**](#install) · [**Features**](#features) · [**Controls**](#controls) · [**Build**](#build--development) · [**Docs**](#docs)

</div>

> **v0.2.0 is out** — Linux x86_64 (AppImage + tarball), macOS arm64 and Windows x86_64 builds, plus a Nix flake and NixOS / Home Manager modules.

blood-mp keeps the proven playback stack — **libmpv** with **FFmpeg** codecs and containers, and **libass** subtitle and overlay rendering — and replaces the interface with a controller, panels and event loop written from scratch in **Blood**. No C bridge, no external Blood packages, no custom decoder or video renderer.

## Highlights

| | |
| --- | --- |
| **688 KiB, one process** | `-Oz` full-LTO release binary (704,408 bytes), direct libmpv FFI with a 20-symbol allowlist and zero external Blood dependencies. |
| **Controller written in Blood** | Layout, hit-testing, ASS event generation, panels, themes, playlist, subtitle study and MPRIS are pure Blood modules. |
| **Fast and lean** | ~103 ms to first frame, ~52 MB idle PSS, 0 dropped frames on 1080p60 playback; lower idle/playing memory than default mpv on the same engine. |
| **Settings that stay out of the way** | Two-level `F2` panel with five themes, wide sliders, segmented choices, inline value editing and a 10-second Keep / Revert guard for UI scale. |
| **Subtitles & dialogue study** | Dual subtitles, live delay, CC/CC2 badges, subtitle search, jump, replay with lead-in and line looping. |
| **Plays what libmpv plays** | Local files, folders, M3U playlists, URLs, stdin, drag-and-drop, resume positions and a compact audio-only card. |
| **Desktop integration** | MPRIS 2.2 and media keys on Linux, screen-saver inhibition, native Windows/macOS windows, NixOS and Home Manager modules. |
| **Cross-platform CI** | Automated tests and release builds on Linux (libmpv 0.37), Nix (mpv 0.42), macOS arm64 and Windows x86_64, plus headless Wayland GUI smoke tests. |

## Screenshots

| Settings (`F2`) | Dialogue study (`F4`) |
| :---: | :---: |
| <img src="docs/screenshots/settings.webp" alt="Subtitles sub-page of the settings panel over Harbor Fog" width="100%"> | <img src="docs/screenshots/study.webp" alt="Dialogue search over Harbor Fog with three matches for signal" width="100%"> |
| **Tracks (`F3`)** | **Playlist (`Tab` / `l`)** |
| <img src="docs/screenshots/tracks.webp" alt="Tracks panel on the Subtitles tab over Harbor Fog" width="100%"> | <img src="docs/screenshots/playlist.webp" alt="Playlist panel over North Station with three entries" width="100%"> |

<p align="center">
  <img src="docs/screenshots/demo.gif" alt="Controller auto-hiding and waking on pointer movement" width="640">
  <br><em>Controls visible → auto-hide → wake on pointer movement.</em>
</p>

The full gallery (`main`, `playlist`, `settings`, `study`, `tracks`, `audio`, `idle`, `demo` and `demo.gif`) lives in [`docs/screenshots/`](docs/screenshots) and is captured headlessly with Xvfb + nested sway from the running player.

**Try it in your browser:** [abeb021.github.io/blood-mp](https://abeb021.github.io/blood-mp/) — an interactive HTML/CSS/JS recreation of the controller over three 20-second clips (**Harbor Fog**, **North Station**, **Rain Window**), plus a recording of the native app. The interactive overlay is labeled as a recreation, not as the native Blood binary.

## Performance

Measured on a real 1080p60 H.264/AAC clip (the 41 s launch master, 139.6 MB) in an isolated headless Xvfb X11 session with VAAPI decode; 3 alternating runs, medians. Both run the same libmpv/FFmpeg/libass engine; the reference is default `mpv` 0.42.0 with its OSC/scripts frontend. Methodology and caveats: [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md).

| Metric | blood-mp 0.2.0+ | mpv 0.42.0 default | Change vs mpv |
| --- | ---: | ---: | ---: |
| Startup to first frame | 103.2 ms | 117.3 ms | −14.1 ms (faster) |
| Idle PSS (10 s window) | 51.9 MB | 52.3 MB | −0.4 MB |
| Idle RSS (10 s window) | 75.7 MB | 76.6 MB | −0.9 MB |
| Idle CPU, one core, 10 s window | 0.00% (<0.1%) | 0.00% (<0.1%) | same |
| Playing PSS, 1080p60 (median) | 122.4 MB | 125.6 MB | −3.2 MB |
| Playing PSS, 1080p60 (peak) | 128.5 MB | 132.2 MB | −3.7 MB |
| Playing RSS (median) | 149.0 MB | 153.0 MB | −4.0 MB |
| Playing CPU, one core | 165.6% | 155.2% | +10.4 pp (host noise) |
| Video / decoder frames dropped (10 s) | 0 | 0 | same |
| Estimated video FPS | 60.0 | 60.0 | same |
| Processes | 1 | 1 | same |
| Frontend binary | 704,408 bytes (687.9 KiB) | — | −46.2% vs previous 1,309,064 B build |

**Wayland/GPU path** (headless Weston, `gpu-next`, direct `vaapi[nv12]` decode, Intel GPU):

| Metric | blood-mp | mpv 0.42.0 default |
| --- | ---: | ---: |
| Startup to first frame | **123.5 ms** | 227.4 ms |
| Idle PSS | **56.9 MB** | 105.6 MB |
| Playing PSS | **92.6 MB** | 144.8 MB |
| Playing RSS | **150.7 MB** | 192.3 MB |
| Playback | 60 fps, 0 dropped frames | 60 fps, 0 dropped frames |
| Playing CPU, one core | 14.6% | 18.4% |

> **103 ms to first frame · 52 MB idle · <0.1% idle CPU · 122 MB playing 1080p60 · 0 dropped frames · 1 process · 688 KiB binary.**

Linux defaults to `gpu-api=opengl`, `cscale=bilinear` and `wayland-internal-vsync=no` (runtime-probed with a libmpv 0.37 fallback); `mpv.conf`, CLI flags such as `--gpu-api=vulkan`, or `--cscale=...` override them. Passive playback does not allocate the full-frame ASS overlay cache until the pointer, keyboard, pause or a panel asks for the controller; the overlay is then hidden again when idle. The release build uses `-Oz` full LTO with blame stripping. Numbers are single-host on a shared Intel i5-12450H.

## Install

### Nix

```sh
nix run github:abeb021/blood-mp
```

Or add the flake and enable the NixOS / Home Manager module:

```nix
# NixOS
programs.blood-mp.enable = true;          # defaultForVideo defaults to true

# Home Manager
programs.blood-mp.enable = true;          # defaultForVideo is opt-in (default false)
```

<details>
<summary><b>NixOS / Home Manager module notes and devBinary</b></summary>

- The Nix package links `mpv-unwrapped` so only libmpv (not mpv's script/yt-dlp wrapper) is in the runtime closure (~717 MiB on x86_64-linux). Nix builds are native-only (`x86_64-linux` and `aarch64-linux` are declared; CI verifies `x86_64-linux`).
- NixOS `defaultForVideo` defaults to `true` and sets system-level defaults only when `xdg.mime.enable` is on. Home Manager's `defaultForVideo` is opt-in: enabling it requires an already enabled `xdg.mimeApps`, registers video types as defaults and added associations with `lib.mkDefault`, and makes Home Manager own `mimeapps.list`. An existing unmanaged `~/.config/mimeapps.list` is not merged (Home Manager backs it up as `mimeapps.list.hm-bak`); declare other associations under `xdg.mimeApps`.
- Both modules accept `programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";`. When set, the `blood-mp` command and `blood-mp.desktop` entry execute the checkout binary directly; `scripts/dev build` updates them without a Home Manager or NixOS switch. `blood-mp-dev` stays available as an alias.
- Full snippets, MIME notes and manual toolchain setup: [`docs/SETUP.md`](docs/SETUP.md).

</details>

### Prebuilt releases

Artifacts are attached to [GitHub Releases](https://github.com/abeb021/blood-mp/releases):

| Platform | Artifact | Notes |
| --- | --- | --- |
| Linux x86_64 | `blood-mp-<version>-x86_64.AppImage` | **Self-contained**: bundles libmpv and its non-glibc shared libraries (still uses system glibc). Run directly or with `--appimage-extract-and-run`. |
| Linux x86_64 | `blood-mp-<version>-x86_64-linux.tar.gz` | Binary, desktop entry, icon and docs. Needs system `libmpv.so.2` 0.37+. |
| macOS arm64 | `blood-mp-<version>-macos-arm64.tar.gz` | macOS 15+, Apple silicon. Install `mpv` with `brew install mpv`; links Homebrew libmpv. |
| Windows x86_64 | `blood-mp-<version>-windows-x86_64.zip` | Windows 10+. Includes `libmpv-2.dll` beside `blood-mp.exe`. |
| Checksums | `SHA256SUMS` | Checksums for all four artifacts. |

The Linux installer verifies the tarball checksum and installs under `$HOME/.local`:

```sh
curl -fsSL https://raw.githubusercontent.com/abeb021/blood-mp/main/install.sh | sh
# options: --version VER, --prefix DIR, --uninstall, -h/--help
#          --local-tarball PATH [--local-sha256sums PATH] (also --file)
# env:     XDG_DATA_HOME, BLOOD_MP_BASE_URL (or BLOOD_MP_RELEASE_URL)
```

It installs `bin/blood-mp`, `share/applications/blood-mp.desktop` (with `Exec`/`TryExec` rewritten for the prefix), the scalable icon and docs (`LICENSE`, `README.md`, `CHANGELOG.md`). Use `--uninstall` with the same `--prefix`/`XDG_DATA_HOME` to remove them.

## Features

**v0.2.0 is released.** Current `main` has **301 automated Blood tests** (v0.2.0 shipped 289; ASan/UBSan pass locally on Linux) and CI covering Linux (libmpv 0.37), Nix (mpv 0.42), macOS arm64 (Homebrew mpv), Windows x86_64 (`libmpv-2.dll`), headless Wayland GUI smoke and Pages deployment.

### Controller & playback

- **Playback:** local files, URLs and `-` (stdin); multiple inputs form a playlist; drag-and-drop replaces the playlist. Audio-only inputs (and album-art-only files) get a real window with a compact audio card.
- **Interface:** mpv-owned video window (native Wayland on Linux/niri/Hyprland; native mpv windows on macOS and Windows), Blood ASS controller overlay, title filling the slot between volume and time (centered when it fits, seamless marquee when too long), clickable bar, seek/volume drag, wheel, auto-hide/fade.
- **Window title & paths:** `<media-title> — blood-mp` (control characters replaced, source capped at 200 bytes, fallback `blood-mp`). Non-UTF-8 Linux filenames are passed to libmpv as raw bytes via `Player.command_bytes`; Windows path helpers handle drive letters, backslashes, relative M3U entries and `file:///C:/` URLs.
- **Error surface:** in-window error pill plus stderr messages for command/playback/config failures; failed playlist entries are skipped when a later entry can play.

### Settings & themes (`F2`)

The settings panel is two-level so navigation stays short. `F2` opens the category list — **Appearance** (Style, Visibility, UI scale, Hide delay, Fade), **Controls** (Hide previous, next, volume) and **Subtitles** (Subtitle size, background, Dual subtitles, delay). Select a category and press `→`/`Enter` (or click it) to open its sub-settings; `Esc` or the header back button returns to the categories.

Inside a sub-page, `↑↓` selects, `←→` steps, and `Enter` edits a non-toggle value inline (or toggles a boolean). Numeric rows use a wide slider under the label/value pill; click or drag anywhere on the track (the pill previews while dragging and applies on release). Choice rows show all options as segmented buttons, and booleans use On/Off switches. Click a value to type an exact number or name; `Enter` validates and applies (numbers clamp to range, theme/visibility names are case-insensitive) and `Esc` cancels.

Changing UI scale previews live and opens a **Keep UI scale X?** card with a 10-second countdown: click **Keep** / press `Enter` / `→` to save, or **Revert** / `Esc` / `←` to restore; otherwise it auto-reverts. Changes apply live and persist through a comment-preserving editor; external edits reload within ~750 ms.

| Row | `config.conf` key | Values |
| --- | --- | --- |
| Style | `ui-style` | `blood`, `clean`, `minimal`, `contrast`, `crimson` (palette only; layout unchanged) |
| Visibility | `ui-visibility` | `auto`, `always`, `never` |
| UI scale | `ui-scale` | 0.50–2.00, step 0.05 |
| Hide delay | `ui-hide-delay` | 0–10 s, step 0.25 (config accepts 0–3600) |
| Fade | `ui-fade` | 0–1 s, step 0.02 (config accepts 0–10; `0` disables fade) |
| Hide previous | `ui-hide-previous` | `yes` / `no` |
| Hide next | `ui-hide-next` | `yes` / `no` |
| Hide volume | `ui-hide-volume` | `yes` / `no` |
| Subtitle size | `sub-font-size` | 0–200 (`0` = Default, mpv default 38) |
| Subtitle background | `sub-background` | `yes` / `no` (background box vs outline + shadow) |
| Dual subtitles | `sub-secondary` | `yes` / `no` (secondary subtitle track via `secondary-sid`) |
| Subtitle delay | `sub-delay` | −10.0…+10.0 s, step 0.1 s |

### Tracks & dual subtitles (`F3`)

The tracks panel switches between **Audio** and **Subtitles** tabs (`←`/`→` or click). Subtitle rows include **Off** when the file has subtitle tracks. Selecting a track sets mpv's `aid`/`sid` and closes the panel. With **Dual subtitles** on, mpv's `secondary-sid` is set to the first non-primary subtitle track; if none exists, the error pill reports `No second subtitle track`. `v` toggles primary subtitles, `j` cycles subtitle tracks, `a` cycles audio tracks. Status badges show speed, zoom, `CC` / `CC off`, `CC2` and non-zero subtitle delay.

### Dialogue study (`F4`)

`F4` opens **Dialogue search**. For local files, blood-mp looks for a sidecar subtitle next to the media: exact matches first (`<stem>.srt`, `.vtt`, `.ass`, `.ssa`, `.sub`), then qualified variants such as `<stem>.en.srt`. If no sidecar exists, lines are captured live from mpv's `sub-text`/`sub-start`/`sub-end` as they render (an embedded subtitle must play once to be captured). Search accepts words (all words, case-insensitive) or a timestamp (`42`, `42:18`, `1:02:03`, `1:02:03.5`); up to 50 results. `Enter` jumps to the selected line and closes the panel; `r` replays the selected/current line with a 250 ms lead-in; `l` toggles a line loop that re-seeks when playback drifts outside the cue. Details: [`docs/STUDY.md`](docs/STUDY.md).

### Open prompt, folders, playlists & clipboard

`o` (or the idle screen's **Open…** button, or `Ctrl+V` directly) opens a prompt accepting:

- URLs (`http://`, `https://`, `rtsp://`, `rtmp(s)://`, `ftp://`, `sftp://`, `smb://`, `file://`, `mms(h)://`, `magnet:?…`) passed to libmpv;
- files and folders, with `~` / `~/` expanded to `$HOME`; folders are scanned for regular non-hidden media files directly inside them in natural sort order;
- M3U/M3U8 playlists (relative entries resolve against the playlist directory; `.pls` paths are accepted through the same line-based parser); up to 5000 entries.

Pasted text (`Ctrl+V`) collapses newlines/tabs and repeated spaces, trims ends, and is capped at 2048 UTF-8 bytes; mpv's clipboard bridge supplies it. Errors such as `Not found: …`, `No media files in folder` or `Cannot read playlist: …` go to the error pill and stderr. Loading a new path closes an open study panel and resets its query/loop state. The playlist panel (`Tab` / `l`) supports click, keyboard selection (`↑`/`↓`, `PgUp`/`PgDn`, `Enter`) and wheel scrolling, and follows playback.

### Idle, resume & compact audio

- **Idle:** launching with no inputs (or finishing the last playlist entry) shows a centered idle card with drop hint, shortcut hints and an **Open…** button; dropping files or opening media starts playback.
- **Resume:** local-file progress is stored in `resume.tsv` (locations below). Entries save every 5 s while playing once position ≥ 5 s, and on end/exit (cleared near the end, ≥ 3 s before duration); at most 200 entries. Opening a local file with a saved position > 5 s (and > 5 s remaining, at least 2 s before end) pauses and offers **Resume** (`Enter`/click) or **Start over** (`Esc`/click, clearing the saved position). URLs, stdin and pseudo-paths are not stored. `--no-config` does not disable the resume store.
- **Compact audio:** when there is no real video track (audio only, or album art only), the controller switches to a centered audio card with title, time, seek bar and full controls; `force-window=yes` keeps a real window.

### MPRIS & media keys (Linux)

blood-mp exports **MPRIS 2.2** on the session bus as `org.mpris.MediaPlayer2.blood_mp` (object `/org/mpris/MediaPlayer2`), so `playerctl`, media keys, status bars and lock screens work:

- **Reads:** `PlaybackStatus`, `Metadata` (`mpris:trackid`, `mpris:length`, `xesam:title`, `xesam:artist`, `xesam:album`, `mpris:artUrl`), `Position`, `Volume`, `Rate`, `LoopStatus`, `Shuffle`, capability flags, root `Identity` / `DesktopEntry` / `Fullscreen` / etc.
- **Controls:** `PlayPause`, `Play`, `Pause`, `Stop`, `Next`, `Previous`, `Seek`, `SetPosition`, `OpenUri`, `Raise`, `Quit`; writable `Volume`, `Rate`, `Fullscreen`, `LoopStatus`, `Shuffle`.
- **ScreenSaver inhibition** (`org.freedesktop.ScreenSaver` `Inhibit` / `UnInhibit`) is held while playing and released while paused/stopped.
- If no session bus is reachable, playback continues normally without MPRIS. The D-Bus wire protocol is implemented in pure Blood (`src/mpris.blood`). See [`docs/MPRIS.md`](docs/MPRIS.md).

### Configuration & platform paths

Config directory: `$XDG_CONFIG_HOME/blood-mp` (default `~/.config/blood-mp`) on Linux, `~/Library/Application Support/blood-mp` on macOS, `%APPDATA%\blood-mp` on Windows. Override with `--config-dir <DIR>` or disable config files with `--no-config`.

| Platform | Config | Resume positions |
| --- | --- | --- |
| Linux | `$XDG_CONFIG_HOME/blood-mp/config.conf` or `~/.config/blood-mp/config.conf` | `$XDG_STATE_HOME/blood-mp/resume.tsv` or `~/.local/state/blood-mp/resume.tsv` |
| macOS | `~/Library/Application Support/blood-mp/config.conf` | `~/Library/Application Support/blood-mp/resume.tsv` |
| Windows | `%APPDATA%\blood-mp\config.conf` | `%LOCALAPPDATA%\blood-mp\resume.tsv` |

`config.conf` is a `key=value` file. The twelve UI/subtitle keys are in the table under [Settings & themes](#settings--themes-f2); two more UI keys are read at startup/live reload:

| Key | Meaning |
| --- | --- |
| `ui-accent` | Accent color, `RRGGBB` or `AARRGGBB` (alpha ignored); overrides the palette accent |
| `ui-font` | Body font family (non-empty; mono font stays `Noto Sans Mono`) |

Any other `sub-*` or `osd-*` key passes through to mpv as a property at startup and live reload (unknown mpv properties are ignored). Unknown keys outside those families are stored but ignored. `config.conf` edits from an editor are picked up within ~750 ms and settings writes preserve comments/order/line endings; `--no-config` disables loading, reload and saving.

`mpv.conf` in the same directory is parsed and validated by blood-mp and applied between built-in defaults and CLI options (CLI wins; profiles/sections ignored; unsafe files are ignored with a warning). `input.conf` is **never** loaded. Full parser rules and key reference: [`docs/CLI.md`](docs/CLI.md).

## Controls

`input.conf` is never loaded — blood-mp uses its own input sections, so bindings are always the same. Uppercase/Shift aliases exist for most letter shortcuts; player hotkeys blood-mp does not rebind (such as `s` for screenshots) keep their mpv defaults.

### Playback & window

| Key / mouse | Action |
| --- | --- |
| `Space` / `k` | Play or pause |
| Click video | Play or pause (a second finger cancels a touch tap) |
| `←` / `→` | Seek 5 s back or forward |
| `Home` / `End` | Jump to start or end |
| `n` / `p` or `>` / `<` | Next / previous playlist entry |
| `Tab` / `l` | Open or close the playlist panel (`l` toggles line loop while study is open) |
| `o` | Open prompt: file, folder, URL or M3U |
| `Ctrl`+`V` | Paste into the active field, or open the prompt prefilled with copied path/URL |
| `Enter` | Contextual: submit prompt, accept resume, jump to study line, pick track, play selected playlist row, advance/toggle setting |
| `r` | Replay selected study line/result, or current/last subtitle line |
| `Alt`+`←` / `Alt`+`→` | Subtitle delay −0.1 s / +0.1 s |
| `Esc` or right click | Back from a settings sub-page; otherwise close panel/prompt/study/resume prompt; otherwise hide controls |
| `s` | Screenshot (mpv default) |
| `q` | Quit |
| Drop files on the window | Replace the playlist with dropped files |
| `↑` / `↓` | Volume +5% / −5% when no panel is open; navigate rows inside panels |
| `m` | Mute / unmute |
| `f` / `F` / `F11` or double click | Toggle fullscreen |
| `[` / `]` | Speed −0.1× / +0.1× |
| `+` / `=` / keypad `+` | Zoom in 10% (`video-zoom +0.1`) |
| `-` / `_` / keypad `-` | Zoom out 10% |
| `z` | Reset zoom to 100% |
| Wheel / two-finger scroll over video | Zoom smoothly (`video-zoom` ±0.15 per unit) |
| `Ctrl` + wheel / two-finger scroll | Zoom ±0.15 per unit from any pointer position |
| Two-finger pinch on touchscreen | Zoom (touchpad pinch is not exposed by mpv; two-finger scroll zooms) |

### Panels & text

| Context | Keys | Action |
| --- | --- | --- |
| Subtitles & tracks | `v`, `j`, `a` | Subtitles on/off, next subtitle, next audio track |
| Panels | `F2`, `F3`, `F4` | Settings & themes, tracks, dialogue study |
| Settings | `↑`/`↓`, `→`/`Enter`, `←`/`→`, `Esc` | Select / open category, inline edit or toggle, adjust value, back |
| Settings (editing) | type, `Enter`, `Esc`, `Ctrl`+`V` | Type value, save, cancel, paste |
| Settings (mouse) | drag/click slider, click segment or switch, click value | Set value, pick choice, toggle, type value |
| Tracks | `←`/`→` or click tabs, `↑`/`↓`, `Enter` | Switch Audio/Subtitles tab, select track, apply (click also picks) |
| Study | type, `Backspace`, `↑`/`↓`, `Enter`, `r`, `l`, `Esc` | Search, select result, jump & close, replay, toggle line loop, close |
| Open prompt | type, `Backspace`, `Enter`, `Esc` | Enter URL/path/folder/M3U (`~` expanded), open, cancel |
| Resume prompt | `Enter`/click Resume, `Esc`/click Start over | Seek to saved position, or clear it and start over |
| Playlist | `↑`/`↓`, `PgUp`/`PgDn`, `Enter`, click, wheel | Select / page / play row, click row, scroll |
| Mouse | Drag seek circle / volume knob | Seek / set volume, committed on release |
| Mouse | Wheel over bar, mute button or volume slider | Volume +5% / −5% (wheel elsewhere ignored; over a panel it scrolls) |
| Mouse & touch | Click bar buttons | Play/pause, prev/next, mute, fullscreen, playlist, settings; click a panel row to activate |

While a prompt, dialogue-search box or inline settings edit is open, typing is routed through a dedicated mpv text input section (ASCII letters/digits/punctuation/space, Unicode via `ANY_UNICODE`, `Backspace`, `Enter`, paste); the normal keys section is temporarily disabled so text does not trigger playback shortcuts. Full binding list: [`docs/RUNTIME.md`](docs/RUNTIME.md).

## Architecture

blood-mp is a Blood front-end around the proven playback engine — FFmpeg for codecs, containers and filtering, libass for subtitle shaping/rendering and overlay rendering, and mpv's `gpu-next` output for video:

- **v1 architecture:** mpv owns the video window (native Wayland on Linux/niri/Hyprland; native mpv windows on macOS/Windows); Blood draws the controller, panels and overlays as ASS via `osd-overlay` and handles mouse/keyboard input through mpv input sections and client messages. Blood does not implement decoders or a video renderer.
- **Zero external Blood dependencies:** our own minimal direct libmpv FFI in `src/mpv.blood` (`extern` declarations + `Link { libs: ["mpv"] }`), no C bridge, no copied C headers, no external Blood packages.
- **Pure Blood controller & features:** controller/layout/ASS, themes, playlist/path/resume library, subtitle study and MPRIS/D-Bus are plain Blood modules testable without a display; MPRIS uses Blood's standard sockets/poll rather than a new C dependency.
- **NixOS/Nix first-class:** flake package, dev shell, desktop entry/icon and NixOS / Home Manager modules (`nixosModules.default`, `homeManagerModules.default`); the Nix build only needs the Blood toolchain/clang/lld and `libmpv` from `mpv-unwrapped` at link/runtime.
- **Native macOS & Windows builds:** platform config/resume paths, default fonts and path helpers; macOS links Homebrew libmpv and Windows uses an import library with a bundled `libmpv-2.dll`. CI builds and tests both platforms.
- **No custom codecs:** FFmpeg/libmpv handles decoding, demuxing, subtitles and output.

| Piece | Choice |
| --- | --- |
| Language | Blood 0.0.26 (pinned) |
| Playback engine | **mpv/libmpv + FFmpeg + libass**: libmpv 2.x (local mpv 0.42.0 / client API 2.6; CI Linux libmpv 0.37, macOS Homebrew mpv, Windows bundled `libmpv-2.dll`), **own direct FFI bindings** in `src/mpv.blood` |
| External Blood deps | **none** (only Blood std) |
| C bridge | **none**; `package.blood` declares an exact `mpv_*` symbol allowlist and platform link settings (`-lmpv` on Linux, Homebrew rpath on macOS, `vendor/mpv` import library on Windows) |
| Video output (v1) | mpv's own window (`vo=gpu-next`, native Wayland on Linux, native window on macOS/Windows, `hwdec=auto-safe`, `force-window=yes`) |
| UI (v1) | ASS overlay rendered by mpv/libass (`osd-overlay`), layout/draw/hit-test in pure Blood |
| Input | mpv input sections (`define-section`, `script-binding <client>/...`) → client messages; a text section while typing in prompts, study search and inline settings edits |
| MPRIS | Pure-Blood D-Bus wire protocol + session-bus client in `src/mpris.blood` over Blood std sockets/poll (Linux only; no new FFI symbols) |
| Packaging | Nix flake + dev shell, NixOS/Home Manager modules, desktop entry/icon; Linux x86_64 tarball and AppImage, macOS arm64 tarball, Windows x86_64 zip with `libmpv-2.dll`, combined `SHA256SUMS`, `install.sh`, tag-driven multi-platform release workflow |
| Website | Static HTML/CSS/JS site in `site/` deployed by GitHub Pages (no external assets or build step) |
| License | MIT (runtime libraries linked dynamically under their own licenses) |

## Build & development

Requires Blood 0.0.26, clang/lld and libmpv (no C headers, no C bridge, no external Blood deps). On Linux the easiest setup is the Nix flake; on macOS install mpv with Homebrew (`brew install mpv`); on Windows place `libmpv-2.dll` and its import library in `vendor/mpv`. Platform packages and manual setup: [`docs/SETUP.md`](docs/SETUP.md).

```sh
nix develop                                   # Blood 0.0.26 + clang/lld + libmpv + ffmpeg
blood check && blood lint && blood test       # 301 tests
scripts/dev build                             # optimized release build -> build/blood-mp (~0.68 MB)
# or: blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp

nix build                                     # -> result/bin/blood-mp (RPATH to libmpv.so.2) + desktop entry/icon
./result/bin/blood-mp
```

### Fast development loop (no Nix rebuild per change)

```sh
scripts/dev build            # blood check + optimized release build -> build/blood-mp
scripts/dev test             # blood check + lint + tests (301)
scripts/dev run film.mkv     # build and run
scripts/dev install-desktop  # user-level blood-mp-dev.desktop + icon pointing at build/blood-mp
scripts/dev uninstall-desktop
```

`scripts/dev` enters the flake dev shell only for the toolchain when needed; it never runs `nix build` or `home-manager switch`. On non-Nix systems, `scripts/dev install-desktop` writes a user-level `blood-mp-dev.desktop` launcher (so it does not shadow a packaged `blood-mp.desktop`) and quotes checkout paths with spaces. On NixOS or Home Manager, set `programs.blood-mp.devBinary = "/home/you/src/blood-mp/build/blood-mp";` instead: the normal `blood-mp` command, launcher and file associations execute the checkout binary directly, and `blood-mp-dev` remains as an alias. `scripts/dev build` updates both without switching.

## Verification & release tooling

- **Tests:** `blood test` runs 301 colocated tests in `src/*_tests.blood` covering CLI, config, controller/layout/hit-testing, ASS output, themes, overlay, input decoding, player integration, library/M3U/resume, subtitle parsing/study, MPRIS wire protocol/dispatch (plus a private dbus-daemon integration test) and direct libmpv FFI. ASan/UBSan runs pass locally on Linux; macOS and Windows build and run the suite in CI.
- **CI workflows (`.github/workflows/`):**
  - [`ci.yml`](.github/workflows/ci.yml) — **Linux** (Ubuntu 24.04, libmpv 0.37): check, lint, tests, build, binary size budget, headless smoke, CLI exit codes, desktop entry/shellcheck/dev-script checks; **Nix** (mpv 0.42): flake check, formatter check, package build and smoke test; **macOS** (macos-26 arm64, Homebrew mpv): check, lint, tests, build, `otool` libmpv check and smoke; **Windows** (windows-2025 x86_64, `libmpv-2.dll`): check, lint, tests, build and smoke.
  - [`gui-smoke.yml`](.github/workflows/gui-smoke.yml) — headless Xvfb + nested sway (libmpv 0.37, `vo=wlshm`): `scripts/gui-smoke.sh` (pixel-diff play/pause/resume, playlist toggle, audio-only window, clean quit, CLI exit codes) and `scripts/compat.sh`.
  - [`release.yml`](.github/workflows/release.yml) — tag `v*` or manual dry run: version metadata, parallel Linux (tarball + AppImage), macOS arm64 and Windows x86_64 builds/tests, artifact verification (`install.sh`, AppImage, macOS tarball, Windows zip), combined `SHA256SUMS` and GitHub release on tags.
  - [`pages.yml`](.github/workflows/pages.yml) — publishes `site/` to GitHub Pages (Settings → Pages → Source: **GitHub Actions**); live at <https://abeb021.github.io/blood-mp/>.
- **Scripts:** `scripts/gui-smoke.sh`, `scripts/bench.sh`, `scripts/bench-video.sh` (headless Xvfb X11 real-video benchmark), `scripts/bench-video-wayland.sh` (headless Weston Wayland/GPU benchmark; both accept optional startup/memory/CPU thresholds), `scripts/check-size.sh` (800 KiB binary budget + section report), `scripts/cli-checks.sh` (headless CLI/config path checks), `scripts/compat.sh` (format/input compatibility matrix), `scripts/screenshots.sh` (headless screenshots + GIF), `scripts/release` (Linux tarball + AppImage), `scripts/release-macos.sh`, `scripts/release-windows.ps1`, `install.sh`.
- **Landing page:** static HTML/CSS/JS in `site/` with local screenshots and demo media in `site/assets`; no external assets, fonts, analytics or build step. Local progressive-enhancement scripts add the interactive controller recreation, recorded-app mode, install tabs, copy buttons and screenshot lightbox; content stays readable and Harbor Fog plays without JavaScript.

## Docs

| Getting started | Internals & reference |
| --- | --- |
| [Setup and building](docs/SETUP.md) | [Controller API](docs/CONTROLLER.md) |
| [CLI and configuration](docs/CLI.md) | [Runtime](docs/RUNTIME.md) |
| [Dialogue study & subtitles](docs/STUDY.md) | [libmpv binding API](docs/MPV_API.md) |
| [MPRIS integration](docs/MPRIS.md) | [Benchmarks](docs/BENCHMARKS.md) |
| [Compatibility matrix](docs/COMPATIBILITY.md) | [Research](docs/RESEARCH.md) |
| [Plan](docs/PLAN.md) | [M0/v0.1 spike record](docs/SPIKE.md) |
| [Changelog](CHANGELOG.md) | [Agent notes](AGENTS.md) |

## Credits & license

**MIT** for this repository's code. The playback engine is **mpv/libmpv**, with **FFmpeg** and **libass** (and other runtime libraries) linked dynamically and carrying their own licenses (LGPL/GPL depending on the build); blood-mp does not vendor them, so Nix or your distribution provides them as separate packages. blood-mp is an independent project and is not affiliated with the mpv, FFmpeg, libass or Blood projects.
