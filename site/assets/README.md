# Site assets

Static assets for the blood-mp landing page (`site/`). Everything is served as-is by GitHub
Pages; there is no build step and no external request.

## Screenshot files

`index.html` uses these 1600×1000 WebP captures from `site/assets/`:

| File | View | Used in |
| --- | --- | --- |
| `main.webp` | Playing a film with dual subtitles, controller, title filling the bar slot between volume and time and CC badges | Open Graph/Twitter preview (`og:image`), not shown on the page |
| `settings.webp` | Settings (`F2`) → Subtitles sub-page with breadcrumb/back button, value sliders, inline value editing, On/Off switches and keycap hints | Settings section |
| `study.webp` | Dialogue search (`F4`) with query `signal` and three sidecar matches | Subtitle section |
| `tracks.webp` | Tracks panel (`F3`) on the Subtitles tab | Tracks section |
| `playlist.webp` | Playlist panel with three entries and a selected row | Open section |
| `audio.webp` | Audio-only compact card (`Blue Hour`) | Mini gallery |
| `idle.webp` | Idle window with hint and Open button | Mini gallery |
| `demo.webp` | Dual subtitles with title filling the bar slot between volume and time and subtitle badges | Mini gallery |

All screenshots are captured from the running player by `scripts/screenshots.sh` in a private
headless Xvfb + nested sway session (`vo=wlshm`) using temporary fixtures with a dark animated
gradient background, two audio tracks, two subtitle tracks and a 7-line sidecar SRT. No user
config, resume state or live desktop session is touched.

Build first (`blood build -o build/blood-mp`). The script needs `Xvfb`, `sway`, `swaymsg`,
`xdotool`, `python3`, `ffmpeg` (with `lavfi`, `gradients`, `aac`, `libx264` or `mpeg4`,
Matroska muxer and SRT encoder), ImageMagick and `scripts/smoke/pixdiff.py`.

`docs/screenshots/` holds the default 1280×720 captures plus `demo.gif` (about 3.4 s, controls
show, auto-hide, wake on motion):

```sh
scripts/screenshots.sh
```

The site frames are 16:10, so the copies in `site/assets/` are captured at 1600×1000 to avoid
cropping the right-hand panels and badges:

```sh
WIDTH=1600 HEIGHT=1000 SUB_FONT_SIZE=52 OUT_DIR=/tmp/blood-mp-site-shots \
  scripts/screenshots.sh
cp /tmp/blood-mp-site-shots/{main,playlist,settings,study,tracks,audio,idle,demo}.webp \
  site/assets/
```

`site/assets/README.md` is not linked from the landing page.

## Demo files

| Clip files | What it is | Used in |
| --- | --- | --- |
| `demo-harbor-fog.mp4` / `.webm` / `-poster.webp` | 20 s, 1280×720, 30 fps: night harbor with a rotating lighthouse beam, fog, lantern on the pier, red buoy and green channel marker; MP4 2.42 MiB, WebM 306 KiB, poster 20 KB | Interactive demo — **Harbor Fog** clip and no-JS fallback |
| `demo-north-station.mp4` / `.webm` / `-poster.webp` | 20 s, 1280×720, 30 fps: foggy North Station with clock, gantry, wet platform, train headlight and a signal that turns from red to green at 0:12; MP4 1.76 MiB, WebM 512 KiB, poster 45 KB | Interactive demo — **North Station** clip |
| `demo-rain-window.mp4` / `.webm` / `-poster.webp` | 20 s, 1280×720, 30 fps: rain-streaked train window over bokeh harbor lights with droplets and slow rivulets; MP4 1.70 MiB, WebM 574 KiB, poster 27 KB | Interactive demo — **Rain Window** clip |
| `native-demo.mp4` | 11.6 s, 1280×720 H.264, no audio recording of the native Linux build (`434 KB`) | **Recorded native app** tab and phone default |
| `native-demo-poster.webp` | 1280×720 WebP poster from the recording | Recorded native app poster |

All three interactive clips are 20 s, 1280×720, 30 fps, H.264 High + AAC stereo 48 kHz MP4s
with `+faststart`, generated locally for the existing seven-cue **Harbor Signal** subtitles
(same timings and EN/FR lines in `site/js/demo.js`). Each has a WebM fallback (VP9 + Opus,
20 s, 1280×720) encoded natively by
[`smear`](https://github.com/alecharmon/smear) with `SMEAR_USE=ours` and no FFmpeg in `PATH`
(`smear -i clip.mp4 -c:v libvpx-vp9 -b:v 0 -crf 40 -c:a libopus -b:a 48k -ac 2 clip.webm`,
route `done by smear: film to vp9`); the first WebM is the no-JS fallback and every clip
switches its MP4/WebM/poster together in the Clip selector. The old minimal gradient clip
was removed once these three were chosen.

The `#demo` section is **not** a WebAssembly or native port. Real WASM would mean porting the
libmpv + FFmpeg + libass stack (or reimplementing it); instead `site/js/demo.js` +
`site/css/demo.css` recreate the Blood controller in HTML, CSS and JavaScript over those
local clips. The recreation mirrors the controller geometry and behaviour:
auto-hiding controller and fade, seamless title marquee, seek/volume drag, five themes
(`blood`, `clean`, `minimal`, `contrast`, `crimson`), the hierarchical Settings panel with wide
sliders, segmented choices, On/Off switches and inline text editing, the 10-second UI-scale
Keep/Revert guard, Tracks, Dialogue search, Playlist, status badges, dual subtitles, delays
and fullscreen. The Clip selector switches between Harbor Fog, North Station and Rain Window
(keeping the same subtitles/title and preserving play/pause state) and resets playback to
0:02, the poster frame. The section labels it as a browser recreation, not the native Blood
binary; all requests stay on the local assets.

On viewports up to 960 px wide the section opens on the **Recorded native app** tab, because
the 1280×720 controller stage is too small to use comfortably on a phone or small tablet; the
interactive tab is still available from the switch with a short note. `native-demo.mp4` is the
current example candidate (an 11.6 s real recording: title marquee, dual subtitles, Settings,
the clean theme, Dialogue search and Playlist). Replace `native-demo.mp4` and
`native-demo-poster.webp` together if a different candidate is chosen; keep 1280×720 and
`+faststart`.

The recording was captured at 30 fps with `grim` under a private headless Xvfb + nested sway
session (`vo=wlshm`) while `xdotool` drove the real `blood-mp` binary. It has no audio track.

## Fonts and icons

- `fonts/instrument-sans.woff2` — Instrument Sans variable font (400–700), self-hosted so the
  page makes no external requests. It is licensed under the SIL Open Font License 1.1; see
  `fonts/OFL-InstrumentSans.txt`.
- `favicon.svg` — the blood-mp icon used as the favicon and header mark.

## Behaviour

- The header and hero **Download** buttons jump to the Install section (`#install`), where the
  direct Linux AppImage, Linux tarball, macOS arm64 and Windows x86_64 downloads live; the hero's
  second button is **GitHub** with the GitHub mark. There is no OS-detection script and no
  JavaScript needed for downloading.
- Gallery screenshots open in a native `<dialog>` lightbox with previous/next controls; without
  JavaScript the links open the image directly.
- Install tabs (NixOS, Home Manager, Linux script, macOS, Windows, From source) sync the
  `?install=` query parameter, support arrow/Home/End keys, and copy buttons copy each code block.
  Without JavaScript all install panels are shown in sequence.
- The `#demo` section defaults to the interactive browser recreation on desktop and offers a
  **Recorded native app** tab; recordings use the custom controls below the video (play/pause,
  seek, time, fullscreen) so the app's own controller bar in the picture stays readable. The
  interactive view has a Clip selector (Harbor Fog, North Station, Rain Window), launcher
  buttons for Settings, Tracks, Dialogue search and Playlist, plus keyboard shortcuts (`Space`,
  arrows, `F2`, `F3`, `F4`, `l`, `f`, `Esc`). Without JavaScript the mode switch, clip selector,
  launchers and interactive panels stay hidden and the Harbor Fog clip plays in a native
  `<video controls>` element.
- The dark hero and demo bands use plain solid colours and red accents; the page has no
  tracking scripts, remote fonts, remote images or third-party JavaScript.
