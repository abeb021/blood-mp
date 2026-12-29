# Site assets

Static assets for the blood-mp landing page (`site/`). Everything here is
served as-is by GitHub Pages; no build step is involved.

## Screenshot files

`index.html` expects these WebP files in this directory. Until a file exists,
the page shows a hand-built CSS/HTML preview of the same view, so a missing
image never leaves a broken frame.

| File | View | Used in |
| --- | --- | --- |
| `main.webp` | Player window with the auto-hiding controller, title chip and badges | Hero, gallery 01 |
| `playlist.webp` | Playlist panel open above the bar | Gallery 02 |
| `settings.webp` | Settings panel (`F2`): theme, accent, UI scale, fade, hide delay | Gallery 03 |
| `study.webp` | Dialogue search panel (`F4`) over dual subtitles | Study section, gallery 04 |
| `tracks.webp` | Tracks panel (`F3`): audio and subtitle tracks | Gallery 05 |
| `audio.webp` | Audio-only playback in its own window | Gallery 06 |
| `idle.webp` | Idle window waiting for input | Gallery 07 |
| `demo.webp` | Dual subtitles on one frame | Gallery 08 |

The maintainer copies them from `docs/screenshots/` once screenshots are
captured there:

```sh
cp docs/screenshots/{main,playlist,settings,study,tracks,audio,idle,demo}.webp site/assets/
```

Notes:

- Preferred frame: **16:10** (for example 1600×1000 or 1920×1200), WebP,
  roughly 60–250 KB each. The page draws frames at `aspect-ratio: 16 / 10`
  with `object-fit: cover`.
- Keep text readable at gallery size (~560 px wide) and at lightbox size
  (~1040 px wide).
- No screenshot should show personal file paths, tokens or unrelated windows.
- Do not reference remote images or fonts from the site; keep everything local
  under `site/`.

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
