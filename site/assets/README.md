# Site assets

Static assets for the blood-mp landing page (`site/`). Everything is served as-is by GitHub
Pages; there is no build step and no external request.

## Screenshot files

`index.html` uses these 1600×1000 WebP captures from `site/assets/`:

| File | View | Used in |
| --- | --- | --- |
| `main.webp` | Playing a film with dual subtitles, controller, title between volume and time in the bottom bar and CC badges | Hero |
| `settings.webp` | Settings panel (`F2`) with grouped appearance, controls and subtitles rows, value pills, On/Off switches and keycap hints | Settings section |
| `study.webp` | Dialogue search (`F4`) with query `signal` and three sidecar matches | Subtitle section |
| `tracks.webp` | Tracks panel (`F3`) on the Subtitles tab | Tracks section |
| `playlist.webp` | Playlist panel with three entries and a selected row | Open section |
| `audio.webp` | Audio-only compact card (`Blue Hour`) | Mini gallery |
| `idle.webp` | Idle window with hint and Open button | Mini gallery |
| `demo.webp` | Dual subtitles with title between volume and time in the bottom bar and subtitle badges | Mini gallery |

All screenshots are captured from the running player in a private headless Wlroots X11 + nested
sway session (`scripts/screenshots.sh`, `vo=wlshm`; the audio-only card uses the same fixture and
config with `vo=x11` under a private Xvfb display) using temporary fixtures with a dark animated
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
- The dark hero and night bands use plain solid colours and red accents; the page has no
  tracking scripts, remote fonts, remote images or third-party JavaScript.
