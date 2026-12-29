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
| `error` | `""` | In-window error pill text (command/playback failure); empty hides it. Rendered verbatim (runtime uses e.g. `"Playback error: loading failed"` / `"Command failed: ..."`), escaped and budget-truncated; when non-empty the runtime keeps the pill/controls visible until fresh activity or a successful action clears it. |
| `theme` | `look.Theme {}` | Copy of the look; tweak fields to customise colours/sizes. `layout` sanitizes invalid/non-finite/negative theme lengths via `look.length`/`look.positive_length` and caps panel rows, so degenerate values cannot trap or allocate unbounded layouts. |

### State transitions (pure)

| Function | Effect |
| --- | --- |
| `State.show(mut s)` / `State.hide(mut s)` | Instant visible+fade 1 / hidden+fade 0. |
| `State.set_visible(mut s, on)` | Calls `show` or `hide`. |
| `State.advance(mut s, dt, want)` | Moves `fade` toward 1 (`want=true`) or 0 at `1 / theme.fade_seconds` per second. Keeps `visible=true` while fading out and clears it at 0. When `theme.fade_seconds == 0` (`ui-fade=0`) show/hide snap immediately with no animation. Invalid `dt <= 0`/NaN is ignored. |
| `State.pointer(mut s, x, y)` | Stores the pointer position. |
| `State.set_hovered(mut s, on)` | Stores the hovered flag. |
| `State.leave(mut s)` | Pointer away: `x = y = -1`, `hovered = false`, cancels a held drag. |
| `State.open_menu(mut s)` / `State.close_menu(mut s)` | Open/close the playlist panel. |
| `State.apply(mut s, action)` | UI-local optimistic updates: toggles `paused`/`muted`/`fullscreen`, opens/closes the menu, applies `PlaylistPlay(i)` (validated index; closes the menu), `SeekTo`, `SpeedBy` (clamped 0.25..4.0), `ZoomBy`/`ZoomReset`. Playback commands are still the caller's job; mpv observations should overwrite these flags. |
| `controller.cancel_press(mut s)` | Clears `pressed`/`press_video` without emitting an action. |
| `State.shown(s)` | `visible && fade > 0`. |
| `State.enabled(s, target)` | False for end-of-playlist Next/Previous, Seek with unknown duration, out-of-range rows, and non-interactive targets. |
| `State.hover_target(s)` | Target under the pointer when `hovered` && shown, else `None`. |

## Layout and hit testing

`State.layout(s) -> Layout` computes geometry from state; `draw` and `hit` use the same
layout. `Layout` exposes named rects (`bar`, `seek`, `play`, `previous`, `next`, `mute`,
`volume`, `fullscreen`, `menu`, `title`, `time`, `panel`, `panel_header`, `error_pill`),
panel scroll state (`row_first`, `row_count`, `row_height`, `rows`), `title_text`,
`time_text`, `error_text`, `show_volume`, `show_previous`, `show_next`, `compact`, and
`spots` (all hit areas in priority order: rows → panel → title → buttons → seek → bar; the
error pill is not a hit target).

`Rect` has `x, y, w, h`, `Rect.has(r, x, y)` and `Rect.fraction(r, x)` (clamped 0..1).
Zero-sized target rects mean the control is hidden at that viewport size.

### Responsive scale

`look.Theme.scale_for(w, h)` returns OSD pixels per layout unit:

- `1.0` at 1280×720, `1.5` at 1920×1080, growing up to `2.2` on large viewports.
- The normal fit clamps at `0.6`..`2.2`, and a fit guard (`h/96`, `w/200`) can shrink the unit
  further on tiny viewports so the bar always fits inside the window.
- Multiplied by `theme.scale` (clamped 0.5..3). `ui-scale` is applied after the base fit; very
  small windows can still produce small controls/text.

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
| playlist panel | Max `theme.panel_rows_max` rows (default 8, hard cap 64), height limited to the room above the bar, hidden when even one row cannot fit. |
| error pill | Shown when `State.error` is non-empty and there is room; centered above the title/bar in the free area left of an open playlist panel, truncated with `…` at ≤80% viewport width, never clickable. |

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
| `press(mut s, x, y) -> Action` | Updates pointer/hovered, hit-tests. Buttons return their action immediately. `Seek`/`Volume` return `None` and set `s.pressed` to start a drag. Empty video sets `press_video` (a click candidate) and returns `None`. Empty bar/title/panel returns `None`. |
| `release(mut s, x, y) -> Action` | Ends a drag: `Seek` → `SeekTo(seek_seconds(s, x))`; `Volume` → `SetVolume(volume_at(s, x))`; a click that started on empty video and was not canceled → `TogglePause`; otherwise `None`. Plain buttons already fired on press. `cancel_press` (second touch finger/canceled mouse state) clears both drag and video-click without an action. |
| `wheel(s, x, y, delta) -> Action` | Over `Bar`, `Mute` or `Volume` only: `VolumeBy(delta * WHEEL_VOLUME_STEP)` (5% per notch, positive = up). Else `None` (video, seek, buttons, panel). |
| `action_for(s, target, x, y, duration) -> Action` | Pure mapping without pointer side effects. `Seek` uses the supplied `duration`; `Volume` uses the drawn track; `Menu` toggles Open/Close; `Row(i)` → `PlaylistPlay(i)`; disabled controls → `None`. |
| `key_action(s, key) -> Action` | `SPACE`/`k`/`K` TogglePause · `LEFT`/`RIGHT` SeekBy ∓5s · `HOME` seek 0 · `END` seek duration (only when duration > 0) · `UP`/`DOWN` VolumeBy ±5 · `m`/`M` mute · `f`/`F`/`F11` fullscreen · `[`/`]` SpeedBy ∓0.1 · `+`/`=`/`KP_ADD` zoom in · `-`/`_`/`KP_SUBTRACT` zoom out · `z`/`Z` reset zoom · `v`/`V` subtitles · `j`/`J` next subtitle · `a`/`A` next audio · `q`/`Q` Quit · `n`/`N`/`>` Next · `p`/`P`/`<` Previous · `TAB`/`l`/`L` open/close menu · `ESC` close menu (or `None`, runtime hides controls). |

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
| `SpeedBy(d)` | `add speed <d>` |
| `ToggleSubtitles` / `NextSubtitle` / `NextAudio` | `cycle sub-visibility` / `cycle sub` / `cycle audio` |
| `ZoomBy(d)` / `ZoomReset` | `add video-zoom <d>` / `set video-zoom 0` |
| `OpenMenu` / `CloseMenu` / `None` | UI only (or `state.apply(action)`) |
| `Quit` | `quit` |

Typical pointer flow (implemented by the runtime in `player.blood`):

1. On mpv `mouse-pos`: `s.pointer(x, y); s.set_hovered(hovered)`; if the pointer leaves
   (`hovered == false` or negative coords), call `s.leave()`. Mouse movement counts as activity
   and wakes hidden controls.
2. On mouse-down binding: refresh the pointer from mpv, call `controller.press(mut s, x, y)`; if
   the returned action is not `None`, call `s.apply(a)` and execute it. For `Seek`/`Volume`,
   press returned `None`; keep `s.pressed`.
3. On mouse-move during a drag: `s.pointer(x, y)`; `s.draw()` shows the live preview tooltip.
4. On mouse-up binding: `let a = controller.release(mut s, x, y)`; execute non-`None` actions.
   A click that started over empty video emits `TogglePause` on release; a second touch finger
   or a canceled state calls `controller.cancel_press` so no pause toggle is emitted.
5. On `ESC`/right-click: close an open panel via `key_action("ESC")` (→ `CloseMenu`), otherwise
   explicitly hide the controls. The hide is not treated as new activity, so the controls stay
   hidden until fresh pointer/key input.

Auto-hide: on mouse/key/seek/load activity, set the visibility target true (and call `s.show()`
or animate with `s.advance(dt, true)` each loop tick). After `theme.hide_delay` seconds without
activity, with no menu open, no drag held, not hovered on a control, not paused and not
buffering, call `s.advance(dt, false)` until `s.visible` becomes false. When `ui-fade=0`
(`theme.fade_seconds == 0`), `advance` snaps instead of animating. `State.draw` returns `""`
whenever `!visible` or `fade <= 0`.

## Drawing

`State.draw(s) -> str` returns newline-separated ASS **event payloads** for mpv's
`osd-overlay` with `format=ass-events`. mpv wraps each line into an `OSD` style event, so
the lines are override blocks + text (e.g. `{\rDefault\an7...}...`) and **not** `Dialogue:`
lines. Send it as:

```
osd-overlay { id: 1, format: "ass-events", data: ass, res_x: 0, res_y: state.h,
              hidden: false, compute_bounds: false }
```

Pass `format: "none"` (or empty data) to clear when `draw()` returns `""`. Geometry is
authored 1:1 in OSD pixels; `res_x = 0` lets mpv derive PlayResX from `res_y` and the
window aspect so square pixels hold, while `res_y = State.h` matches `osd-dimensions`.
Output depends only on `State` (including `theme`, `fade` and `error`).

Layers drawn, bottom to top: title chip (bottom-center above the bar; speed/zoom badges at
top-right, playlist panel above the bar), bar shadow/fill, seek track + progress + preview
segment + knob, volume track/fill/knob, hover/pressed button plates, icons, right-aligned time
label, seek tooltip, buffering pill, and the error pill when `State.error` is non-empty (escaped
and truncated to fit). All colours and opacities are multiplied by `fade`; at `fade = 0.5`
alphas are `&H80&`. User text (title, playlist labels, error text) is escaped so
braces/backslashes/control characters cannot inject override tags.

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
seek/volume value mapping, press/release/wheel/key actions, click-on-video pause/cancel
semantics, state transitions and fade (including `ui-fade=0` snapping), edge-case inputs,
escaping/truncation, draw emptiness when hidden, error pill rendering, icon changes for
pause/mute/fullscreen, disabled navigation, hover/drag tooltips, volume mute dimming,
buffering/speed/zoom badges, playlist panel rows/scrolling/empty state, theme overrides,
fade alphas and degenerate inputs. They are part of the 134 colocated tests in
`src/*_tests.blood`; run with `blood test` inside `nix develop` (or otherwise make
`libmpv.so.2` discoverable to native test binaries; see `SETUP.md`).

## Known limits / next steps

- The controller layer is pure: it does not read/write mpv; `main.blood`/`player.blood`/
  `overlay.blood` wire properties, commands and `osd-overlay` into it.
- Widths are estimated, not measured with `compute_bounds`.
- Playlist panel: rows are click-only (`PlaylistPlay`); there is no independent panel scroll,
  keyboard row selection, add/remove/reorder, or focus traversal yet. The panel is capped at 8
  rows (`theme.panel_rows_max`, hard-capped at 64) and can be hidden/overlap title or badges on
  very small or narrow viewports. Tracks/subtitles/chapters/settings panels are future work.
- Small viewports shrink the responsive scale (including below the comfort floor via the fit
  guard), so buttons/text/hit areas can be below accessible minimum sizes; there is no
  minimum-window-size enforcement.
- There is no subtitle/track indicator or separate volume tooltip yet; `sub-visibility` is
  tracked by the runtime but not drawn.
- If `blood-lint.json` carries an `unwired_export` allowance, it is for public helper APIs; the
  controller is wired into the runtime. See `docs/MPV_API.md`/lint config for the current
  allowance status.
