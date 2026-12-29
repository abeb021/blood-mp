# Controller API (`src/controller.blood`, `src/look.blood`, `src/ass.blood`)

The v1 controller is a **pure Blood layer**: state in, layout + hit targets + ASS overlay
events out. It has no mpv/FFI imports, no I/O and no global state, so it is fully unit-tested
under `blood test`. The integration layer feeds it observed mpv properties and turns returned
`Action` values into mpv commands.

```
src/look.blood         theme constants and scalar helpers
src/ass.blood          pure ASS string/tag/vector-drawing builders
src/controller.blood   State, Layout, hit testing, actions, STATE transitions, draw
```

## Quick start

```blood
let s = controller.State {
    w: 1920.0, h: 1080.0,
    title: "Film.mkv",
    time_pos: 125.0, duration: 3600.0,
    playlist_count: 3, playlist_index: 0,
}
// Overlay: pass ass to osd-overlay with format=ass-events, res_x/state.w, res_y/state.h.
let ass = s.draw()
// Pointer / mouse:
let target = controller.hit(s, 500.0, 1000.0)   // controller.Target
let action = controller.press(mut s, 500.0, 1000.0)
let released = controller.release(mut s, 500.0, 1000.0)
```

`controller` also doubles as the namespace prefix in docs: methods such as `State.draw`
are called as `s.draw()` or `controller.State.draw(s)`.

## `controller.State`

All lengths/coordinates are **OSD pixels** (same space as `w`/`h` and `osd-dimensions`).

| Field | Default | Meaning |
| --- | --- | --- |
| `w`, `h` | `0` | Viewport size in OSD pixels. Zero/NaN/invalid gives an empty layout and empty draw. |
| `title` | `""` | Media title shown in the bottom-center chip above the bar (auto-truncated/escaped; centers in the free area left of an open playlist panel). |
| `time_pos`, `duration` | `0` | Seconds. `duration <= 0` or non-finite = unknown: no seek progress, no total time, seek inert. |
| `paused` | `false` | Picks play (triangle) vs pause (bars) icon. |
| `volume` | `100` | 0..100, mapped linearly (clamped) on the volume slider; values outside are clamped when drawn. |
| `muted` | `false` | Speaker icon switches to an X; volume slider dims. |
| `fullscreen` | `false` | Fullscreen icon switches between enter/exit corner brackets. |
| `buffering`, `buffering_percent` | `false`, `0` | Center pill "Buffering" or "Buffering 42%". |
| `playlist_index`, `playlist_count` | `0`, `0` | 0-based current entry and count; prev/next enable only when there is a neighbour; the panel scrolls around `playlist_index`. |
| `playlist` | `[]` | Optional panel row titles; missing/empty entries render as "Item N". |
| `speed` | `1` | Playback rate; a top-right badge appears when it is not ~1x. |
| `zoom` | `0` | mpv `video-zoom` (log2 scale: `0` = 100%, `1` = 200%); a top-right badge shows the rounded percentage when not 100%. |
| `x`, `y` | `-1` | Pointer position in OSD pixels; negative/outside means away. |
| `hovered` | `false` | True while the pointer is over the window (mpv `mouse-pos.hovered`). Gates hover plates/tooltips. |
| `visible` | `true` | Master visibility switch. If false, `draw` returns `""` and `hit` returns `Target.None`. |
| `fade` | `1` | Current opacity 0..1. Fade-out keeps `visible` true until `advance` reaches 0. |
| `menu_open` | `false` | Shows the playlist panel. |
| `pressed` | `Target.None` | Control currently held (seek/volume drag). |
| `press_video` | `false` | True while a press started over empty video; release toggles pause. |
| `theme` | `look.Theme {}` | Copy of the look; tweak fields to customise colours/sizes. |

### State transitions (pure)

| Function | Effect |
| --- | --- |
| `State.show(mut s)` / `State.hide(mut s)` | Instant visible+fade 1 / hidden+fade 0. |
| `State.set_visible(mut s, on)` | Calls `show` or `hide`. |
| `State.advance(mut s, dt, want)` | Moves `fade` toward 1 (`want=true`) or 0 at `1 / theme.fade_seconds` per second. Keeps `visible=true` while fading out and clears it at 0. Invalid `dt <= 0`/NaN is ignored. |
| `State.pointer(mut s, x, y)` | Stores the pointer position. |
| `State.set_hovered(mut s, on)` | Stores the hovered flag. |
| `State.leave(mut s)` | Pointer away: `x = y = -1`, `hovered = false`, cancels a held drag. |
| `State.open_menu(mut s)` / `State.close_menu(mut s)` | Open/close the playlist panel. |
| `State.apply(mut s, action)` | UI-local optimistic updates: toggles `paused`/`muted`/`fullscreen`, opens/closes the menu, applies `PlaylistPlay(i)` and closes the menu. Playback commands are still the caller's job; mpv observations should overwrite these flags. |
| `controller.cancel_press(mut s)` | Clears `pressed`/`press_video` without emitting an action. |
| `State.shown(s)` | `visible && fade > 0`. |
| `State.enabled(s, target)` | False for end-of-playlist Next/Previous, Seek with unknown duration, out-of-range rows, and non-interactive targets. |
| `State.hover_target(s)` | Target under the pointer when `hovered` && shown, else `None`. |

## Layout and hit testing

`State.layout(s) -> Layout` computes geometry from state; `draw` and `hit` use the same
layout. `Layout` exposes named rects (`bar`, `seek`, `play`, `previous`, `next`, `mute`,
`volume`, `fullscreen`, `menu`, `title`, `time`, `panel`, `panel_header`), panel scroll
state (`row_first`, `row_count`, `row_height`, `rows`), `title_text`, `time_text`,
`show_volume`, `show_previous`, `show_next`, `compact`, and `spots` (all hit areas in
priority order: rows → panel → title → buttons → seek → bar).

`Rect` has `x, y, w, h`, `Rect.has(r, x, y)` and `Rect.fraction(r, x)` (clamped 0..1).
Zero-sized target rects mean the control is hidden at that viewport size.

### Responsive scale

`look.Theme.scale_for(w, h)` returns OSD pixels per layout unit:

- `1.0` at 1280×720, `1.5` at 1920×1080, capped at `2.2` on large viewports.
- Floors at `0.6` for small windows, with a fit guard (`h/96`, `w/200`) so the bar always fits.
- Multiplied by `theme.scale` (clamped 0.5..3).

At unit scale 1 the bar is 64 px high with 16 px margins, 34 px buttons, 14 px text, a 4 px
seek line with 5.5 px knob, a 72 px volume slider and a 300 px playlist panel.

### Compact behaviour

Layout is identical to drawing, tested at 1280×720, 1920×1080, 640×360, 400×800, 320×180,
240×140, 160×90 and 100×60:

| Condition (inner bar width in units) | Result |
| --- | --- |
| `>= 400` | Volume slider shown. |
| `>= 300` | Previous/next buttons shown (dimmed when `enabled` is false; hidden below). |
| always | Play, mute, menu, fullscreen, seek bar, play/pause state, time label (when it fits), title chip (if room above bar), buffering pill, speed/zoom badges. |
| title | Bottom-center above the bar (centered in the area left of an open playlist panel), truncated with `…` to fit ≤62% of viewport width and hidden if there is no room. |
| playlist panel | Max 8 rows (`theme.panel_rows_max`), height limited to the room above the bar, hidden when even one row cannot fit. |

### Targets

`Target`: `None, Bar, Seek, Play, Previous, Next, Mute, Volume, Fullscreen, Menu, Title,
Panel, Row(u64)`.

- `hit(s, x, y)` returns `None` when hidden, outside `0..w`/`0..h`, or over empty video;
  otherwise the first spot containing the point. `Bar` is empty bar background.
- `Seek` and `Volume` are hit across their full rect (including vertical padding).
- The volume slider's drawn track is inset by the knob radius: `volume_at(s, x)` maps the
  track 0..100; `seek_seconds(s, x)` maps the seek bar 0..duration (both clamp outside).

## Input and actions

| Function | Behaviour |
| --- | --- |
| `press(mut s, x, y) -> Action` | Updates pointer/hovered, hit-tests. Buttons return their action immediately. `Seek`/`Volume` return `None` and set `s.pressed` to start a drag. Empty video sets `press_video` and returns `None`. Clicking empty bar/title/panel returns `None`. |
| `release(mut s, x, y) -> Action` | Ends a drag: `Seek` → `SeekTo(seek_seconds(s, x))`; `Volume` → `SetVolume(volume_at(s, x))`; a click that started on empty video → `TogglePause`; otherwise `None`. |
| `wheel(s, x, y, delta) -> Action` | Over `Bar`, `Mute` or `Volume`: `VolumeBy(delta * WHEEL_VOLUME_STEP)` (5% per notch, positive = up). Else `None`. |
| `action_for(s, target, x, y, duration) -> Action` | Pure mapping without pointer side effects. `Seek` uses the supplied `duration`; `Volume` uses the drawn track; `Menu` toggles Open/Close; `Row(i)` → `PlaylistPlay(i)`; disabled controls → `None`. |
| `key_action(s, key) -> Action` | `SPACE`/`k` TogglePause · `LEFT`/`RIGHT` SeekBy ∓5s · `HOME`/`END` seek · `UP`/`DOWN` VolumeBy ±5 · `m` mute · `f`/`F11` fullscreen · `[`/`]` SpeedBy ∓0.1 · `+`/`=` zoom in · `-` zoom out · `z` reset zoom · `v` subtitles · `j` next subtitle · `a` next audio · `q` Quit · `n`/`>` Next · `p`/`<` Previous · `TAB`/`l` open/close menu · `ESC` close menu (or `None`). |

`Action`: `None, TogglePause, SeekTo(f64), SeekBy(f64), SetVolume(f64), VolumeBy(f64),
ToggleMute, ToggleFullscreen, Next, Previous, Quit, OpenMenu(Target), CloseMenu,
PlaylistPlay(u64), SpeedBy(f64), ToggleSubtitles, NextSubtitle, NextAudio, ZoomBy(f64),
ZoomReset`.

Suggested mpv wiring (integration layer):

| Action | Suggested command |
| --- | --- |
| `TogglePause` | `cycle pause` |
| `SeekTo(t)` / `SeekBy(d)` | `seek <t> absolute+exact` / `seek <d> relative+exact` |
| `SetVolume(v)` / `VolumeBy(d)` | `set volume <v>` / `add volume <d>` |
| `ToggleMute` / `ToggleFullscreen` | `cycle mute` / `cycle fullscreen` |
| `Next` / `Previous` | `playlist-next` / `playlist-prev` |
| `PlaylistPlay(i)` | `playlist-play-index <i>` |
| `OpenMenu` / `CloseMenu` | UI only (or `state.apply(action)`); `None`/`Quit` → `quit` for Quit |
| `Quit` | `quit` |

Typical pointer flow:

1. On mpv `mouse-pos`: `s.pointer(x, y); s.set_hovered(hovered)`; if the pointer leaves
   (`hovered == false` or negative coords), call `s.leave()`.
2. On mouse-down binding: `let a = controller.press(mut s, x, y)`; if `a` is not `None`, call
   `s.apply(a)` and execute it. For `Seek`/`Volume`, press returned `None`; keep `s.pressed`.
3. On mouse-move during a drag: `s.pointer(x, y)`; `s.draw()` shows the live preview tooltip.
4. On mouse-up: `let a = controller.release(mut s, x, y)`; execute non-`None` actions.

Auto-hide: on mouse/key activity, set the visibility target true (and call `s.show()` or
animate with `s.advance(dt, true)` each loop tick). After `theme.hide_delay` seconds without
activity, with no menu open, no drag held, not hovered on a control and not paused, call
`s.advance(dt, false)` until `s.visible` becomes false. `State.draw` returns `""` whenever
`!visible` or `fade <= 0`.

## Drawing

`State.draw(s) -> str` returns newline-separated ASS **event payloads** for mpv's
`osd-overlay` with `format=ass-events`. mpv wraps each line into an `OSD` style event, so
the lines are override blocks + text (e.g. `{\rDefault\an7...}...`) and **not** `Dialogue:`
lines. Send it as:

```
osd-overlay { id: 1, format: "ass-events", data: ass, res_x: state.w, res_y: state.h,
              hidden: false, compute_bounds: false }
```

Pass `format: "none"` (or empty data) to clear when `draw()` returns `""`. Geometry is
authored 1:1 in OSD pixels, so `res_x`/`res_y` should equal `State.w`/`State.h`. Output
depends only on `State` (including `theme` and `fade`).

Layers drawn, bottom to top: title chip (+ speed badge, playlist panel), bar shadow/fill,
seek track + progress + preview segment + knob, volume track/fill/knob, hover/pressed
button plates, icons, right-aligned time label, seek tooltip, buffering pill. All colours
and opacities are multiplied by `fade`; at `fade = 0.5` alphas are `&H80&`. User text
(title, playlist labels) is escaped so braces/backslashes/control characters cannot inject
override tags.

## Look

`look.Theme` holds every colour (`look.Ink { rgb: "RRGGBB", opacity }`) and scalar:
surfaces (`bar`, `panel`, `tooltip`, `surface`), `accent`, `text`, `dim`, `track`,
`hairline`, `shadow`; fonts (`font = "Noto Sans"`, `mono = "Noto Sans Mono"`); sizes
(`scale`, `bar_height`, `bar_margin`, `bar_padding`, `bar_radius`, `button`, `seek_*`,
`volume_*`, `text_size`, `small_size`, `title_*`, `panel_*`, `tooltip_*`, `buffering_*`,
`badge_*`); timing (`fade_seconds = 0.18`, `hide_delay = 2.5`). The default is the dark
"blood" style: `0E1116` bar at 88%, `141920` panel, `E5383B` red accent, `F4F6F9` text.

Scalar helpers: `look.blood()` (returns `Theme {}`), `look.clamp01`, `Theme.scale_for`,
`Ink.fade`, `lerp`, `smooth`, `fade_alpha` and `parse_rgb` (`#RRGGBB` normalisation).

## ASS builders

`src/ass.blood` is a pure, dependency-free helper layer used by the controller and
tested directly: `color("E5383B") -> "&H3B38E5&"`, `alpha(0.5) -> "&H80&"`, `escape`,
`num`, `align`, `pos`, `font`, `font_size`, `bold`, `border`, `shadow`, `blur`,
`primary`/`primary_alpha`, `alpha_tag` (`\alpha&H..&`), `italic`, `fade`, `outline`,
`shadow_color`, `block`, `text`, `drawing`, `event`, `timestamp`, `dialogue` (full
`Dialogue:` lines for complete `.ass` scripts), and vector path builders
`rect_path`, `rounded_rect_path`, `circle_path`, `polygon_path`, `triangle_path`,
`line_path`, `paths` (all closed fills for `\p1`, coordinates in pixels, malformed inputs
degrade to empty/no-op rather than trapping). Malformed colours fall back to black.

## Text formatting

- `clock(seconds) -> "m:ss"` or `"h:mm:ss"` from an hour up; negative/NaN/infinite → `"0:00"`;
  clamps above `99:59:59`.
- `truncate(text, size, room)` — ellipsis to a pixel budget; `text_width` estimates
  rendered width (libass measures only while drawing). Wide/CJK chars count as two cells.
- `speed_label(speed)` — `"1x"`, `"1.5x"`, `"0.75x"`; invalid rates show `"1x"`.

## Tests

`src/look_tests.blood`, `src/ass_tests.blood`, `src/controller_tests.blood` cover theme
helpers, color/alpha/escape/tag/path output, clock/speed/truncation, exact geometry at
1280×720, responsive/compact layouts, hit-testing each control and viewport corners,
seek/volume value mapping, press/release/wheel/key actions, state transitions and fade,
escaping/truncation, draw emptiness when hidden, icon changes for pause/mute/fullscreen,
disabled navigation, hover/drag tooltips, volume mute dimming, buffering/speed badges,
playlist panel rows/scrolling/empty state, theme overrides, fade alphas and degenerate
inputs. Run with `blood test` (or `BLOOD_TEST_VM=1 blood test` when `libmpv.so.2` is not in
the native loader path).

## Known limits / next steps

- Pure layer only: it does not read/write mpv; `main.blood`/`overlay.blood` must wire
  properties, commands and `osd-overlay`.
- Widths are estimated, not measured with `compute_bounds`.
- No keyboard focus traversal or per-row remove/reorder in the playlist panel yet; rows
  only select an entry (`PlaylistPlay`). Tracks/subtitles/chapters panels are future work.
- `blood-lint.json` currently allows `unwired_export` because the integration entry does
  not call the controller yet; once `main.blood` wires it, the allow entry can be removed.
