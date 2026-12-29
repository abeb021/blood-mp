# Site assets

Static assets for the blood-mp landing page (`site/`). Everything here is
served as-is by GitHub Pages; no build step is involved.

## Screenshot files

`index.html` expects these WebP files in this directory. Until a file exists,
the page shows a hand-built CSS/HTML preview of the same view, so a missing
image never leaves a broken frame.

| File | View | Used in |
| --- | --- | --- |
| `main.webp` | Player window with the auto-hiding controller, dual subtitles (English + French), title chip and `CC` / `CC2` badges | Hero, gallery 01 |
| `playlist.webp` | Three-item playlist panel open above the bar, second row keyboard-selected | Gallery 02 |
| `settings.webp` | Settings panel (`F2`): all 12 rows, with the "Dual subtitles" row selected | Gallery 03 |
| `study.webp` | Dialogue search panel (`F4`) with query `signal` and 3 sidecar matches over dual subtitles | Study section, gallery 04 |
| `tracks.webp` | Tracks panel (`F3`) on the Subtitles tab: Off / English / Français, English selected | Gallery 05 |
| `audio.webp` | Audio-only playback as a compact card (`Blue Hour`) | Gallery 06 |
| `idle.webp` | Idle window waiting for input, with hint text and the Open button | Gallery 07 |
| `demo.webp` | Dual subtitles on one frame (English + French) with controls and `CC` / `CC2` badges | Gallery 08 |

## Regenerating

All screenshots come from the real player via `scripts/screenshots.sh`, which
runs it in a private headless Xvfb + nested sway session (`vo=wlshm`) with
ffmpeg-generated temporary fixtures (an MKV with two audio and two subtitle
tracks, a 7-line sidecar SRT, a second video and an audio-only m4a) and
temporary `--config-dir` / XDG directories. No user config, resume state or
live desktop session is touched.

Build first (`blood build -o build/blood-mp`). The script needs `Xvfb`, `sway`,
`swaymsg`, `xdotool`, `python3`, `ffmpeg` (with `lavfi`, `aac`, `libx264` or
`mpeg4`, Matroska muxer and SRT encoder), ImageMagick, and the repo helper
`scripts/smoke/pixdiff.py`.

`docs/screenshots/` holds the default 1280×720 captures plus `demo.gif`
(~3.4 s, 600×338, controls show → auto-hide → wake on motion):

```sh
scripts/screenshots.sh
```

The site frames are **16:10** (`aspect-ratio: 16 / 10`, `object-fit: cover`),
so the copies in `site/assets/` are captured at **1600×1000** to avoid cropping
the right-hand panels and status badges. The controller scales with viewport
height automatically, so keep `UI_SCALE=1`; only the subtitle font size is
raised to match:

```sh
WIDTH=1600 HEIGHT=1000 SUB_FONT_SIZE=52 OUT_DIR=/tmp/blood-mp-site-shots \
  scripts/screenshots.sh
cp /tmp/blood-mp-site-shots/{main,playlist,settings,study,tracks,audio,idle,demo}.webp \
  site/assets/
```

Notes:

- `site/assets/*.webp` are 1600×1000 WebP (~6–64 KB each); the default
  1280×720 run from `docs/screenshots/` is ~4–43 KB per still.
- Keep text readable at gallery size (~560 px wide) and at lightbox size
  (~1040 px wide).
- No screenshot may show personal file paths, tokens or unrelated windows.
  Fixtures are generated in temporary directories and playlist rows use the
  generated media titles (`Night Shift`, `Harbor Signal`, `Blue Hour`).
- Do not reference remote images or fonts from the site; keep everything local
  under `site/`.
- `docs/screenshots/demo.gif` is an animation reference and is not referenced
  by `site/index.html`; the site's gallery uses the `demo.webp` still.

## How the fallback works

- The mock preview is the default layer inside each `.shot` frame.
- `<img class="shot-img" src="assets/<name>.webp" ...>` is layered on top.
  `site/js/main.js` fades it in on `load` and hides it on `error`, leaving the
  mock visible. Without JavaScript (`html:not(.js)`), images are shown directly.
- The gallery lightbox shows the real screenshot when loaded and enlarges the
  mock preview otherwise.

## Other files

- `favicon.svg` — browser icon, derived from `packaging/blood-mp.svg`
  (keep both in sync if the app icon changes).
