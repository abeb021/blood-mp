# Controller API (`src/controller.blood`, `src/look.blood`, `src/themes.blood`, `src/ass.blood`)

The v0.1 controller is a **pure Blood layer**: state in, layout + hit targets + ASS overlay
events out. It has no mpv/FFI imports, no I/O and no global state, so it is fully unit-tested
under `blood test`. The integration layer (`player.blood`) feeds it observed mpv properties and
turns returned `Action` values into mpv commands or runtime effects.

```
src/look.blood         theme struct, scalar helpers and the default "blood" palette
src/themes.blood       built-in palettes (blood, clean, minimal, contrast, crimson)
src/ass.blood          pure ASS string/tag/vector-drawing builders
src/controller.blood   State, Layout, targets, actions, transitions, panels, hit-test, draw
```

## Quick start

```blood
let s = controller.State {
    w: 1920.0, h: 1080.0,
    title: "Film.mkv",
    time_pos: 125.0, duration: 3600.0,
    playlist_count: 3, playlist_index: 0,
}
// Overlay: pass ass to osd-overlay with format=ass-events, res_x=state.w, res_y=state.h.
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

### Playback, pointer and overlay fields

| Field | Default | Meaning |
| --- | --- | --- |
| `w`, `h` | `0` | Viewport size in OSD pixels. Zero/NaN/invalid gives an empty layout and empty draw. |
| `title` | `""` | Media title shown in the bottom bar control row (fills the slot between the volume slider and time label; centered when it fits, marquee-scrolled and clipped when too long) or truncated on the audio card. |
| `error` | `""` | In-window error pill text (command/playback/config failure); empty hides it. Rendered verbatim (escaped/budget-truncated), not clickable. |
| `time_pos`, `duration` | `0` | Seconds. `duration <= 0`/non-finite = unknown: no seek progress, no total time, seek inert. |
| `paused` | `false` | Picks play (triangle) vs pause (bars) icon. |
| `volume` | `100` | 0..100, mapped linearly (clamped) on the volume slider. |
| `muted` | `false` | Speaker icon switches to an X; volume slider dims. |
| `fullscreen` | `false` | Fullscreen icon switches between enter/exit corner brackets. |
| `buffering`, `buffering_percent` | `false`, `0` | Center pill "Buffering" or "Buffering 42%". |
| `playlist_index`, `playlist_count` | `0`, `0` | 0-based current entry and count; prev/next enabled only with a neighbour; panel scrolls around selection. |
| `playlist` | `[]` | Optional panel row titles; missing/empty entries render as "Item N". |
| `speed` | `1` | Playback rate; badge when not ~1x. |
| `zoom` | `0` | mpv `video-zoom` (log2 scale: `0` = 100%, `1` = 200%); badge shows rounded percentage when not 100%. |
| `x`, `y` | `-1` | Pointer position in OSD pixels; negative/outside means away. |
| `hovered` | `false` | True while pointer is over the window (mpv `mouse-pos.hovered`). Gates hover plates/tooltips. |
| `visible` | `true` | Master visibility switch. If false, `draw` returns `""` and `hit` returns `Target.None`. |
| `fade` | `1` | Current opacity 0..1. Fade-out keeps `visible` true until `advance` reaches 0. |
| `title_phase` | `0` | Seconds into the title marquee cycle; reset when the title changes or the overlay hides. |
| `menu_open` | `false` | Shows the playlist panel. |
| `pressed` | `Target.None` | Control currently held (seek/volume drag). |
| `press_video` | `false` | True while a press started over empty video; release toggles pause. |
| `theme` | `look.Theme {}` | Copy of the active look. `layout`/`draw` sanitize invalid/non-finite/negative theme lengths via `look.length`/`look.positive_length` and cap panel rows. |

### Settings panel fields

| Field | Default | Meaning |
| --- | --- | --- |
| `settings_open` | `false` | Settings panel visible. |
| `settings_page` | `0` | `0` = category list (Appearance / Controls / Subtitles), `1..3` = the matching sub-page. |
| `settings_index` | `0` | Selected row on the current page (0..2 on the root; 0..4 / 0..2 / 0..3 in the sub-pages). |
| `settings_editing` | `false` | True while a non-toggle setting's value is being edited inline via the text input section. |
| `settings_edit_index` | `0` | Global settings row (0..11) currently being edited. |
| `settings_edit_text` | `""` | Inline edit buffer (max `SETTINGS_EDIT_MAX_BYTES = 64` bytes). |
| `settings_edit_fresh` | `false` | True after opening edit with the prefilled value; the first typed character replaces it and Backspace clears it. |
| `settings_edit_invalid` | `false` | Set when `Enter` rejects the typed value; cleared on the next edit or accepted value. |
| `scale_confirm` | `false` | True while a changed UI scale waits for Keep/Revert (10 s countdown). |
| `scale_revert` | `1.0` | Scale restored on Revert or timeout (the pre-change scale). |
| `scale_confirm_left` | `0.0` | Seconds remaining before automatic revert (starts at `SCALE_CONFIRM_SECONDS = 10`). |
| `look_name` | `"blood"` | Active theme preset name (displayed on row 0). |
| `visibility` | `"auto"` | `auto`/`always`/`never` (row 1). |
| `hide_previous`, `hide_next`, `hide_volume` | `false` | Hide those bar controls (rows 5–7). |
| `sub_font_size` | `0` | 0 = Default/38; otherwise 1..200 (row 8). |
| `sub_background` | `false` | Subtitle background box vs outline (row 9). |
| `sub_secondary` | `false` | Dual subtitles (row 10). |
| `sub_delay` | `0` | Subtitle delay seconds -10..10 (row 11). |

Settings row metadata is exposed by `settings_key(index)` (canonical `config.conf` key),
`settings_label(index)` (UI label), `settings_value(state, index)` (formatted value), and
`settings_adjust(state, index, dir)` (next `ApplySetting` action for `dir` -1/0/+1).
The 12 rows in fixed order are:

| Index | Label | Key | Adjust behavior |
| --- | --- | --- | --- |
| 0 | Style | `ui-style` | cycles the 5 presets (wraps) |
| 1 | Visibility | `ui-visibility` | cycles `auto`/`always`/`never` (wraps) |
| 2 | UI scale | `ui-scale` | ±0.05, clamped 0.50–2.00 |
| 3 | Hide delay | `ui-hide-delay` | ±0.25, clamped 0–10 |
| 4 | Fade | `ui-fade` | ±0.02, clamped 0–1 |
| 5 | Hide previous | `ui-hide-previous` | toggles yes/no |
| 6 | Hide next | `ui-hide-next` | toggles yes/no |
| 7 | Hide volume | `ui-hide-volume` | toggles yes/no |
| 8 | Subtitle size | `sub-font-size` | ±1, clamped 0–200 (`0` shown as `Default`) |
| 9 | Subtitle background | `sub-background` | toggles yes/no |
| 10 | Dual subtitles | `sub-secondary` | toggles yes/no |
| 11 | Subtitle delay | `sub-delay` | ±0.1 s, clamped -10..+10 (shown signed) |

`settings_row_count()` returns 12. `ui-accent`/`ui-font` are config-file keys only (no row).

The panel is two-level: `settings_row_count()` still counts the 12 settings, while
`SETTINGS_CATEGORY_COUNT = 3` and the category helpers map them to pages —
`settings_category_count(cat)` (5/3/4), `settings_category_start(cat)` (0/5/8),
`settings_category_of(index)`, `settings_category_label(cat)` ("Appearance"/"Controls"/
"Subtitles"), `settings_category_hint(cat)`, `settings_page_row_count(page)` (3 rows on the root
page, category size on sub-pages), `settings_global_row(page, row)` and
`normalize_settings_page(page)`. `settings_edit_value(state, index)` returns the raw
prefill text for inline editing, and `settings_edit_canonical(index, text)` validates and
canonicalizes typed text exactly like the runtime config ranges (then returns `.None` for
toggles or invalid input). Slider rows are described by `settings_is_slider`,
`settings_slider_range`, `settings_slider_current`, `settings_slider_fraction`,
`settings_slider_value` (quantized to the row step), `settings_slider_canonical`,
`settings_format_numeric` and `settings_slider_fraction_at` (pointer x → fraction);
segmented choice rows by `settings_is_choice`, `settings_choice_count`, `settings_choice_label`
and `settings_choice_index`.

### Tracks fields

| Field | Default | Meaning |
| --- | --- | --- |
| `audio_tracks` | `[]` | `Vec<TrackItem>` audio rows (runtime supplies id/label/selected). |
| `sub_tracks` | `[]` | `Vec<TrackItem>` subtitle rows, first an `Off` row with id `-1` when the file has subtitles. |
| `tracks_open` | `false` | Tracks panel visible. |
| `tracks_tab` | `0` | `0` = Audio, `1` = Subtitles. |
| `tracks_index` | `0` | Selected row in the active tab (clamped by runtime/apply). |
| `sub_visible` | `true` | Primary subtitle visibility; drives `CC` / `CC off` badge and `Off` row selection. |

`TrackItem { id: i64 = -1, label: str = "", selected: bool = false }`.

### Study fields

| Field | Default | Meaning |
| --- | --- | --- |
| `study_open` | `false` | Dialogue search panel visible. |
| `study_query` | `""` | Search text (typed via `text_append`/`text_backspace` or pasted via `text_paste`). |
| `study_results` | `[]` | `Vec<StudyRow { start, end, text }>`. |
| `study_index` | `0` | Selected result. |
| `study_loop_line` | `false` | Line-loop active; header shows `Loop line`. |
| `study_status` | `""` | Status note under the input (`N matches`, loaded/captured messages, etc.). |

### Prompt, playlist, idle, resume and audio fields

| Field | Default | Meaning |
| --- | --- | --- |
| `prompt_kind` | `PromptKind.None` | `None` or `Open` (open file/folder/URL prompt). |
| `prompt_text` | `""` | Open prompt text (typed via `text_append`/`text_backspace` or pasted via `text_paste`). |
| `playlist_selected` | `0` | Keyboard/wheel selection in the playlist panel; follows `playlist_index` when the panel is closed. |
| `idle` | `false` | Idle screen (runtime sets true initially/after last entry); replaces the bar with a centered card. |
| `resume_prompt` | `false` | Resume prompt visible. |
| `resume_position`, `resume_duration` | `0` | Saved position/duration for display and acceptance. |
| `audio_only` | `false` | Compact audio mode (no real video track): centered audio card instead of bar. |

### State transitions (pure)

| Function | Effect |
| --- | --- |
| `State.show(mut s)` / `State.hide(mut s)` | Instant visible+fade 1 / hidden+fade 0. |
| `State.set_visible(mut s, on)` | Calls `show` or `hide`. |
| `State.advance(mut s, dt, want)` | Moves `fade` toward 1/0 at `1 / theme.fade_seconds` per second; keeps `visible=true` while fading out, clears at 0. When `theme.fade_seconds == 0` (`ui-fade=0`) snaps immediately (even with non-positive `dt`). Invalid `dt <= 0`/NaN ignored otherwise. |
| `State.pointer(mut s, x, y)` / `State.set_hovered(mut s, on)` / `State.leave(mut s)` | Pointer tracking; `leave` clears position/hover and cancels a held drag/click. |
| `State.open_menu(mut s)` / `State.close_menu(mut s)` / `State.close_panels(mut s)` | Playlist panel open/close; `close_panels` closes playlist, settings, tracks and study (prompt/resume are closed by their own actions). |
| `State.text_active(s)` | True while `prompt_kind != None` or `study_open` (runtime enables the text input section). |
| `State.text_append(mut s, text)` / `State.text_backspace(mut s)` | Append/UTF-8-safe delete on the active prompt or study query; editing study resets `study_index = 0`. |
| `State.close_panels(mut s)` | Closes playlist/settings/tracks/study, resets `settings_page` and clears any inline settings edit. |
| `State.reset_title_scroll(mut s)` / `State.advance_title(mut s, dt)` | Reset / advance `title_phase` for the bar marquee (non-finite/non-positive `dt` ignored; returns whether phase changed). |
| `State.title_marquee_active(s)` | True when the bar is shown, the media title overflows its slot and the marquee should tick; mirrors the layout title-slot geometry without building hit spots. |
| `State.scale_confirm_seconds(s)` / `State.advance_scale_confirm(mut s, dt)` | Ceiling countdown display / decrement `scale_confirm_left` (returns true at 0, keeping the flags until `ScaleRevert` executes). |
| `sanitize_paste(text)` / `State.text_paste(mut s, text)` | Normalize clipboard text for the active single-line field: collapse CR/LF/TAB and repeated spaces, trim ends, cap at 2048 UTF-8 bytes on a codepoint boundary; append to the active field and return whether anything was pasted (`false` when no field is active or the text is empty/whitespace). |
| `State.apply(mut s, action)` | UI-local effects: optimistic pause/mute/fullscreen/seek; open/close panels (opening Settings resets to the root page and row 0; `close_panels` resets `settings_page`); playlist selection/play/page; speed clamp 0.25..4.0; zoom ±10; settings values (`apply_setting` filters allowed values; a changed `ui-scale` starts/resets the Keep/Revert confirmation with `scale_confirm_left = 10` while keeping the original `scale_revert`); page-aware `SettingsMove`/`SettingsEnter`/`SettingsBack`/`SettingsEdit`; inline edit state survives only `.None`/`.SettingsEdit` actions, `.SettingsEditReject` sets the invalid flag, and other actions clear editing; `ScaleKeep` clears the confirmation keeping the new scale, `ScaleRevert` restores `scale_revert` and clears it; tracks/study/playlist moves; study jump time; loop toggle; prompt open/submit/cancel; resume accept/dismiss. Playback commands remain the caller's job. |
| `controller.cancel_press(mut s)` | Clears `pressed`/`press_video` without emitting an action. |
| `State.shown(s)` | `visible && fade > 0`. |
| `State.enabled(s, target)` | False for end-of-playlist Next/Previous, Seek with unknown duration, out-of-range rows/tabs/pages, invalid `SettingSlider`/`SettingChoice` (wrong page or option) and non-interactive targets; true for play/mute/volume/fullscreen/menu/settings/open etc. |
| `State.hover_target(s)` | Target under pointer when `hovered && shown`, else `None`. |
| `State.track_count(s)` | Row count of the active tracks tab. |

## Layout and hit testing

`State.layout(s) -> Layout` computes geometry from state; `draw` and `hit` use the same layout.

`Layout` exposes bar/dock rects (`bar`, `seek`, `play`, `previous`, `next`, `mute`, `volume`,
`fullscreen`, `menu`, `settings`, `title`, `time`, `error_pill`), playlist panel
(`panel`, `panel_header`, `row_height`, `row_first`, `row_count`, `rows`), settings panel
(`settings_panel`, `settings_header`, `settings_footer`, `settings_page`, `settings_row_height`,
`settings_row_first`, `settings_row_count`, `settings_rows`, `settings_controls`, `settings_back`),
tracks panel (`tracks_panel`,
`tracks_header`, `tracks_tab_audio`, `tracks_tab_subs`, `tracks_row_height`,
`tracks_row_first`, `tracks_row_count`, `tracks_rows`), study panel (`study_panel`,
`study_header`, `study_input`, `study_status_rect`, `study_footer`, `study_row_height`,
`study_row_first`, `study_row_count`, `study_rows`), prompt/idle/resume/audio geometry
(`prompt_panel`, `prompt_input`, `idle_panel`, `idle_open`, `resume_panel`, `resume_accept`,
`resume_dismiss`, `audio_panel`, `audio_title`, `audio_time`), text fields (`title_text`,
`title_overflow`, `title_offset`, `title_period`, `time_text`, `error_text`), scale-confirm
modal geometry (`scale_confirm_panel`, `scale_keep`, `scale_revert`), `show_volume`,
`show_previous`, `show_next`, `compact`, and `spots` (all hit areas, topmost first). Zero-sized
rects mean the control is hidden at that viewport size. `title` is the full control-row slot
when shown (not shrink-wrapped to the text); `title_overflow`/`title_offset`/`title_period`
drive the marquee clip and seamless copy spacing.

### Responsive scale

`look.Theme.scale_for(w, h)` returns OSD pixels per layout unit:

- `1.0` at 1280×720, `1.5` at 1920×1080, growing up to `2.2` on large viewports.
- The normal fit clamps at `0.6`..`2.2`, and a fit guard (`h/96`, `w/200`) shrinks further on
  tiny viewports so the bar always fits.
- Multiplied by `theme.scale` (clamped 0.5..2.0, from `ui-scale`); very small windows can still
  produce small controls/text.

At unit scale 1 the bar is 64 px high with 16 px margins: 4 px top padding, a 22 px seek row,
a 34 px control row and 4 px bottom padding; 14 px text, a 4 px seek line with 5.5 px knob, a
72 px volume slider and a 300 px playlist panel. The time label is right-aligned next to the
menu button (8 px gap) and shrink-wrapped to its text. The title owns the entire free slot
between the volume slider (or mute button when volume is hidden) and the time label, minus
`title_gap` (10 px) on each side; its 26 px height is centered vertically in the control row.
When the full title is wider than the slot it runs a seamless marquee: the title is drawn
twice as two clipped ASS text events separated by `TITLE_MARQUEE_GAP = 48` layout units, and
scrolls left linearly at `TITLE_MARQUEE_SPEED = 56` layout units/s. The loop period is
`title_period = full_text_width + gap`; `title_offset` is `phase * speed` modulo that period,
so when copy A leaves the left edge copy B is already exactly where A started and the wrap is
invisible (no end hold or rewind jump). Both events use `\clip(x1,y1,x2,y2)` to the slot;
content is capped at `TITLE_RENDER_MAX_BYTES = 2048` bytes on a UTF-8 boundary (the player also
caps observed titles at 2048 bytes).

### Compact and panel behavior

| Condition (inner dock width in units) | Result |
| --- | --- |
| `>= 400` | Volume slider shown (`ui-hide-volume` can hide it). |
| `>= 300` | Previous/next buttons shown (`ui-hide-previous`/`next` can hide them; dimmed when disabled). |
| `>= 220` | Settings + playlist buttons shown; below that playlist only. |
| always | Play, mute, fullscreen, seek bar, time label (when it fits), title in the control row (if room), buffering pill, speed/zoom/CC/CC2/delay badges. |
| title | Fills the control row between the volume slider (or mute when volume is hidden) and the time label; centered when it fits, clipped/marquee-scrolled when it overflows; hidden if no room. `Target.Title` covers the full slot. Panels open above the bar, so the title never collides with them. |
| playlist panel | Right-aligned above dock; max `theme.panel_rows_max` rows (default 8, hard cap 64), scrolled to keep `playlist_selected` roughly centered; hidden if no room. |
| settings panel | Right-aligned above dock; width `max(panel_width, 440)` units; 46 px header, 30 px footer, 14 px padding. Root page (`settings_page = 0`): 3 category cards, 58 px rows, descriptions and `›` chevrons; footer `↑↓ Navigate`, `→ Open`, `Esc Close`. Sub-pages (`1..3`): 54 px rows for the category's settings (5/3/4), scrolled around selection if needed; header has a back button (`settings_back`, `Target.SettingsBack`) and `Settings › Category` breadcrumb. Non-toggle rows have a top line with label + clickable 96-unit value pill and a 20-unit control line beneath: numeric rows use a full-width slider hit rect (`SETTINGS_CONTROL_INSET = 16`, `SETTINGS_TRACK_HEIGHT = 4`, `SETTINGS_KNOB_RADIUS = 6`) with accent fill + white knob, choice rows (Style/Visibility) use equal-width segmented buttons (`SETTINGS_CONTROL_HEIGHT = 20`) showing every option. Toggles show On/Off + larger 40×22 switch; footer `↑↓ Navigate`, `←→ Change`, `Enter Edit`/`Toggle`, `Esc Back`. Editing a non-toggle row swaps the value pill for a text field with cursor (`fit_input_text`), tints the pill on invalid input and shows `Enter Save`, `Esc Cancel`. |
| tracks panel | Right-aligned above dock; width `max(panel_width, 320)` units; Audio/Subtitles tabs; up to 12 rows; "No tracks" when empty. |
| study panel | Centered above dock; header, query input, optional status line, up to 12 results, footer hints; hidden if no room. |
| prompt | Centered modal; header, input, hint; sits above the dock if present. |
| resume prompt | Centered modal card: title, `Continue from <time>?`, duration, Resume / Start over buttons. |
| idle | Early layout: only the centered idle card (title, drop/open hints, shortcut line, Open… button) and the open prompt; no bar/panels/badges/error pill. |
| compact audio (`audio_only`) | Centered audio card: title, time, seek bar, same control row (play/prev/next/mute/volume/fullscreen/settings/menu), no bottom bar/title. |
| error pill | In normal mode, shown when `State.error` is non-empty and there is room; centered above the bar in free area left of open panels, budget-truncated, never clickable. |

### Targets

`Target`: `None, Bar, Seek, Play, Previous, Next, Mute, Volume, Fullscreen, Menu, Settings, Title,
Panel, Row(u64), SettingRow(u64), SettingSlider(u64), SettingChoice(u64, u64), SettingsBack,
ScaleKeep, ScaleRevert, TrackTab(u64),
TrackRow(u64), StudyRow(u64), Open, ResumeAccept, ResumeDismiss, Tracks, Study, Prompt`.

- `hit(s, x, y)` returns `None` when hidden, outside `0..w`/`0..h`, or over empty video;
  otherwise the first spot containing the point. Hit spots are ordered topmost first: prompt
  panel, resume buttons/panel, study rows/panel, track tabs/rows/panel, settings back button,
  settings slider/choice controls, settings rows/panel, playlist rows/panel, title, bar buttons,
  seek, volume, bar.
- `Seek` and `Volume` are hit across their full rect. `volume_at(s, x)` maps the inset volume
  track 0..100; `seek_seconds(s, x)` maps the seek bar 0..duration (both clamp outside).
- `Target.Tracks`/`Study`/`Prompt`/`Title`/`Panel`/`Bar` are non-interactive (used for hit
  regions/no-op actions); `Open` is the idle Open… button; `ResumeAccept`/`ResumeDismiss` are
  modal buttons.

## Input and actions

| Function | Behaviour |
| --- | --- |
| `press(mut s, x, y) -> Action` | Updates pointer/hovered, hit-tests. `Seek`/`Volume`/`SettingSlider` set `s.pressed` and return `None` (drag). Empty video sets `press_video` (unless idle) and returns `None`. Buttons/rows/tabs/choices map via `action_for` immediately. |
| `release(mut s, x, y) -> Action` | Ends a drag: `Seek` -> `SeekTo(seek_seconds)`; `Volume` -> `SetVolume(volume_at)`; `SettingSlider(global)` -> `ApplySetting(key, settings_slider_canonical(index, fraction))`; a non-canceled click that started over empty video -> `TogglePause`; otherwise `None`. |
| `cancel_press(mut s)` | Clears drag/click without action (second touch finger or canceled mouse state). |
| `wheel(s, x, y, delta) -> Action` | Hidden controller: `None`. Over `Bar`/`Mute`/`Volume`/`Title`: `VolumeBy(delta * 5.0)`. Over an open panel (`Row`, `Panel`, `SettingRow`, `TrackRow`, `TrackTab`, `StudyRow`): `PlaylistMove` / `SettingsMove` / `TracksMove` / `TracksTab` (wheel over tabs switches tab) / `StudyMove` by ±1 (wheel up = previous). Over empty video (no target): `ZoomBy(delta * 0.15)` so two-finger touchpad scrolling zooms the picture directly. Else `None` (seek/buttons/closed panel). |
| `action_for(s, target, x, y, duration) -> Action` | Pure mapping without pointer side effects. `ScaleKeep`/`ScaleRevert` map to the matching actions while `scale_confirm` is active. `SettingRow(i)` opens category `i` on the root page (`SettingsEnter(i)`); on a sub-page it toggles boolean rows or returns `SettingsEdit(global)` for value rows (so clicking a value never increments by accident); `SettingChoice(global, option)` applies that option directly when it differs from the current value and returns `None` when already selected; `SettingSlider(global)` returns `None` because press starts a drag and `release` computes the quantized `ApplySetting` from the pointer position; `SettingsBack` returns `SettingsBack`; `TrackTab(i)` -> `TracksTab(i)` if changing; `TrackRow(i)` -> `TrackPick(tracks_tab, id)`; `StudyRow(i)` -> `StudyJump(start)`; `Open` -> `PromptOpen`; `ResumeAccept` -> `ResumeAccept(pos)`; `ResumeDismiss` -> `ResumeDismiss`; disabled targets -> `None`. |
| `key_action(s, key) -> Action` | Contextual keyboard mapping; see table below. Text characters are handled by the runtime via `text_append`/`text_backspace`, and clipboard paste via `text_paste`. |

### `key_action` precedence and mapping

0. **UI-scale confirmation modal** (`scale_confirm`): `ESC`/`LEFT` -> `ScaleRevert`;
   `ENTER`/`RIGHT` -> `ScaleKeep`; every other key -> `None`.
1. **Open prompt modal** (`prompt_kind != None`): `ESC` -> `PromptCancel`; `ENTER` ->
   `PromptSubmit(prompt_text)` only when trimmed text is non-empty, else `None`; every other key
   -> `None`.
1b. **Inline settings edit** (`settings_editing`): `ESC` -> `SettingsEditCancel`; `ENTER`
   validates via `settings_edit_canonical` and returns `ApplySetting(key, canonical)` or
   `SettingsEditReject`; other keys return `None` (printable text/Backspace/paste go through the
   text input section).
2. **`ESC`**: from a settings sub-page -> `SettingsBack`; otherwise closes
   study/settings/tracks/playlist -> `CloseMenu`; else if resume prompt is open ->
   `ResumeDismiss`; else `None` (runtime hides controls).
3. **Function keys** (before panel blocks): `F2` toggles settings (`CloseMenu` if open, else
   `OpenMenu(Settings)`); `F3` toggles tracks; `F4` toggles study.
4. **Resume prompt**: `ENTER` -> `ResumeAccept(resume_position)`.
5. **Study open**: `UP`/`DOWN` -> `StudyMove(∓1)`; `ENTER` -> `StudyJump(start of selected
   clamped result)` (or `None` if no results); `r`/`R` -> `StudyReplay`; `l`/`L` ->
   `StudyToggleLoop`; any other key -> `None` (typing/navigation is routed by the runtime text
   section).
6. **Settings open** (not editing): `UP`/`DOWN` -> `SettingsMove(∓1)`. On the root page
   `LEFT` is inert and `RIGHT`/`ENTER` -> `SettingsEnter(selected category)`. On a sub-page
   `LEFT`/`RIGHT` -> `settings_adjust(global row, ∓1)`; `ENTER` toggles boolean rows or returns
   `SettingsEdit(global)` for value rows. Unhandled keys continue to later global mappings.
7. **Tracks open**: `UP`/`DOWN` -> `TracksMove(∓1)`; `LEFT` -> `TracksTab(-1)`; `RIGHT` ->
   `TracksTab(1)`; `ENTER` -> `TrackPick(tracks_tab, selected clamped row)` when the tab has
   rows. Unhandled keys continue to later global mappings.
8. **Playlist panel open**: `UP`/`DOWN` -> `PlaylistMove(∓1)`; `PGUP`/`PGDWN` ->
   `PlaylistPage(∓1)`; `ENTER` -> `PlaylistPlay(selected clamped row)` when count > 0. When the
   panel is closed, `PGUP`/`PGDWN` -> `None`.
9. **Global special keys**: `o`/`O` -> `PromptOpen`; `r`/`R` -> `StudyReplay`;
   `Alt+LEFT`/`ALT+LEFT` -> `ApplySetting("sub-delay", current - 0.1)` (clamped -10..10);
   `Alt+RIGHT`/`ALT+RIGHT` -> current + 0.1.
10. **Global bindings**: `SPACE`/`k`/`K` -> `TogglePause`; `LEFT`/`RIGHT` -> `SeekBy(∓5)`;
    `HOME` -> `SeekTo(0)`; `END` -> `SeekTo(duration)` only when duration > 0; `UP`/`DOWN` ->
    `VolumeBy(±5)`; `m`/`M` -> `ToggleMute`; `f`/`F`/`F11` -> `ToggleFullscreen`; `q`/`Q` ->
    `Quit`; `n`/`N`/`>` -> `Next`; `p`/`P`/`<` -> `Previous`; `TAB`/`l`/`L` -> close playlist
    if open else `OpenMenu(Menu)`; `BS` -> `None`; `[`/`]` -> `SpeedBy(∓0.1)`; `v`/`V` ->
    `ToggleSubtitles`; `j`/`J` -> `NextSubtitle`; `a`/`A` -> `NextAudio`;
    `+`/`=`/`KP_ADD` -> `ZoomBy(0.1)`; `-`/`_`/`KP_SUBTRACT` -> `ZoomBy(-0.1)`;
    `z`/`Z` -> `ZoomReset`; unknown -> `None`.

Keys are mpv-style names (`SPACE`, `LEFT`, `PGDWN`, ...) plus letter shortcuts; `key_action`
is pure and does not mutate state.

`Action`:

```
None, TogglePause, SeekTo(f64), SeekBy(f64), SetVolume(f64), VolumeBy(f64),
ToggleMute, ToggleFullscreen, Next, Previous, Quit, OpenMenu(Target), CloseMenu,
PlaylistPlay(u64), SpeedBy(f64), ToggleSubtitles, NextSubtitle, NextAudio, ZoomBy(f64),
ZoomReset, ApplySetting(str, str), SettingsMove(i64), SettingsEnter(u64), SettingsBack,
SettingsEdit(u64), SettingsEditCancel, SettingsEditReject, ScaleKeep, ScaleRevert,
TracksMove(i64), TracksTab(i64),
TrackPick(u64, i64), StudyMove(i64), StudyJump(f64), StudyReplay, StudyToggleLoop,
PromptOpen, PromptSubmit(str), PromptCancel, PlaylistMove(i64), PlaylistPage(i64),
ResumeAccept(f64), ResumeDismiss
```

Suggested mpv wiring for the original actions is implemented in `player.blood` (`command_for` /
`Session.execute`); see [`RUNTIME.md`](RUNTIME.md#actions--commands-and-runtime-handling) for the
full action table including `ApplySetting`, track picks, study, prompt and resume handling.

Typical pointer flow (implemented by the runtime):

1. On mpv `mouse-pos`: pointer/hovered update; leaving calls `leave()`. Valid hovered motion is
   activity and wakes hidden controls.
2. Before mouse press/release/wheel the runtime refreshes the pointer from mpv's `mouse-pos`
   directly (events can lag key messages).
3. On mouse-down: if hidden, show first; `controller.press`; execute non-`None` action. Drags
   stay in `s.pressed` showing a live preview.
4. On mouse-up: `controller.release`; execute non-`None` action; canceled states call
   `cancel_press` (second finger on touchscreens) so no pause toggle is emitted.
5. `ESC`/right-click: close an open panel/prompt/study through `key_action("ESC")`; otherwise
   hide the controls. The hide is not treated as new activity (`hidden_by_user`), so controls
   stay hidden until fresh input.

Auto-hide/visibility policy (`ui-visibility`): `auto` hides after `theme.hide_delay` unless a
panel/prompt/resume/idle/error/paused/buffering/hover/drag is active; `always` stays visible
until explicitly hidden; `never` only shows modal UI (panels/prompts/idle/error pill). File
launches start with the controls hidden (`Session.start_loading`) until activity or a modal
state wakes them, so the first frame does not send an unused overlay; the idle screen still
shows when no media is loaded. Fresh activity clears an explicit hide. When `ui-fade=0`,
`advance` snaps instead of animating. `State.draw` returns `""` whenever `!visible` or
`fade <= 0`.

## Drawing

`State.draw(s) -> str` returns newline-separated ASS **event payloads** for mpv's
`osd-overlay` with `format=ass-events`. mpv wraps each line into an `OSD` style event, so the
lines are override blocks + text (e.g. `{\rDefault\an7...}...`) and **not** `Dialogue:` lines.
Send it as:

```
osd-overlay { id: 1, format: "ass-events", data: ass, res_x: 0, res_y: state.h,
              hidden: false, compute_bounds: false }
```

Pass `format: "none"` (or empty data) to clear when `draw()` returns `""`. Geometry is authored
1:1 in OSD pixels; `res_x = 0` lets mpv derive PlayResX from `res_y` and window aspect so square
pixels hold, while `res_y = State.h` matches `osd-dimensions`.

Normal-mode drawing order (bottom to top): error pill (accent ring, verbatim text), top-right
status badges (`speed`, `zoom`, `CC`/`CC off`, `CC2`, delay), panels in the order
playlist/settings/tracks/study/resume; the settings root/sub-page cards; dock surface (bar
with the clipped/marquee title in the control row, or the compact audio card), seek
bar/tooltip/knob, volume/controls/hover plates/icons, time label,
buffering pill, and finally the UI-scale Keep/Revert confirmation card (with a full-viewport
hit shield) when active. In idle mode only the idle card and open prompt are drawn. In compact audio mode
the audio card replaces the bar/title. All colours/opacities multiply by `fade`; user text is escaped so
braces/backslashes/control characters cannot inject override tags. `status_badges(s)` returns
the badge labels for a state.

## Look and themes

`look.Theme` holds colours (`look.Ink { rgb: "RRGGBB", opacity }`) and scalar geometry/timing:
surfaces (`bar`, `panel`, `tooltip`, `surface`), `accent`, `text`, `dim`, `track`, `hairline`,
`shadow`; fonts (`font = "Noto Sans"`, `mono = "Noto Sans Mono"`); sizes (`scale`, `bar_*`,
`button`, `seek_*`, `volume_*`, `text_size`, `small_size`, `title_*`, `panel_*`, `tooltip_*`,
`buffering_*`, `badge_*`); timing (`fade_seconds = 0.18`, `hide_delay = 2.5`). The default
"blood" theme is a dark palette: `0E1116` bar at 92%, `141920` panel, `E5383B` red accent,
`F4F6F9` text.

`src/themes.blood` adds four palette-only presets — `clean` (light), `minimal` (neutral
graphite), `contrast` (black/white/yellow), `crimson` (slate/crimson-orange) — layered on the
default geometry/fonts so switching never shifts layout. API: `look.THEME_NAMES` (cycle order),
`look.theme_names()`, `look.theme_by_name(name)` (trimmed/case-insensitive, unknown -> blood),
`look.theme_index(name)` (unknown -> 0), and `look.next_theme(current, dir)` for wrapping cycle
steps. `controller.THEME_PRESETS` mirrors the 5 names.

Scalar helpers: `look.clamp01`, `Theme.scale_for`, `Ink.fade`, `lerp`, `smooth`, `fade_alpha`,
`parse_rgb` (`#RRGGBB` normalization), `length`, `positive_length` (sanitizing caps at
`MAX_LENGTH = 4096`).

## ASS builders

`src/ass.blood` is a pure, dependency-free helper layer used by the controller and tested
directly: `color("E5383B") -> "&H3B38E5&"`, `alpha(0.5) -> "&H80&"`, `escape`, `num`, `align`,
`pos`, `font`, `font_size`, `bold`, `border`, `shadow`, `blur`, `primary`/`primary_alpha`,
`alpha_tag`, `italic`, `fade`, `outline`, `shadow_color`, `block`, `text`, `drawing`, `event`,
`timestamp`, `dialogue` (full `Dialogue:` lines for complete `.ass` scripts), and vector path
builders `rect_path`, `rounded_rect_path`, `circle_path`, `polygon_path`, `triangle_path`,
`line_path`, `paths` (closed fills for `\p1`, coordinates in pixels, malformed inputs degrade to
empty/no-op instead of trapping). Malformed colours fall back to black.

## Text formatting

- `clock(seconds) -> "m:ss"` or `"h:mm:ss"` from an hour up; negative/NaN/infinite -> `"0:00"`;
  clamps above `99:59:59`.
- `truncate(text, size, room)` — ellipsis to a pixel budget; `text_width` estimates rendered
  width (libass measures only while drawing). Wide/CJK chars count as two cells.
- `speed_label(speed)` — `"1x"`, `"1.5x"`, `"0.75x"`; invalid rates show `"1x"`.
- `zoom_label(zoom)` / `zoom_is_normal(zoom)` — percentage badge / ~100% check.
- `sub_delay_label(delay)` — signed `"s"` label or `""` when negligible/invalid.
- `clock`/`settings_value` format settings values (`Default`, `yes`/`no`, `+0.3` etc.).

## Tests

`src/look_tests.blood`, `src/themes_tests.blood`, `src/ass_tests.blood` and
`src/controller_tests.blood` cover theme helpers and preset palettes/contrast sanity, color/alpha/
escape/tag/path output, clock/speed/zoom/truncation, exact geometry at 1280×720,
responsive/compact layouts, hit-testing each control/viewport corner, seek/volume mapping,
press/release/wheel/key actions, click-on-video pause/cancel semantics, state transitions and
fade (`ui-fade=0` snapping), edge-case inputs, escaping/truncation, draw emptiness when hidden,
error pill rendering, icon changes, disabled navigation, hover/drag tooltips, volume dimming,
buffering/speed/zoom/CC/delay badges, playlist panel rows/scrolling/selection/paging, settings
panel (root categories, sub-page mapping, slider drag preview/release mapping and snapping, segmented choice clicks, inline edit prefill/validation/state/cursor, UI-scale Keep/Revert confirmation layout/countdown/keys/clicks/shield, pills/On-Off switches/back button/breadcrumb/keycap footers, layout/scroll/hit/click, page-aware keys), full-slot title layout/clipping/marquee phases/overflow cap, clipboard paste sanitization/UTF-8 size caps/routing, tracks panel (tabs, rows,
Off, picks), study panel (query editing/backspace, results/search status, layout/scroll/hit,
loop state), prompt/idle/resume/compact-audio layout and actions, theme overrides, fade alphas
and degenerate inputs. They are part of the **301** colocated tests in `src/*_tests.blood`; run
with `blood test` inside `nix develop` (or otherwise make `libmpv.so.2` discoverable to native
test binaries; see `SETUP.md`).

## Known limits / next steps

- The controller layer is pure: it does not read/write mpv; `main.blood`/`player.blood`/
  `overlay.blood` wire properties, commands, persistence and `osd-overlay` into it.
- Widths are estimated, not measured with `compute_bounds`.
- Playlist panel now supports keyboard selection, paging (`PgUp`/`PgDn`), `Enter`, click and
  wheel scrolling, but still has no add/remove/reorder/save UI, recent-files UI, drag reorder or
  independent focus traversal. It is capped at `theme.panel_rows_max` (default 8, hard cap 64)
  and may overlap title/badges on very small viewports.
- Settings panel has the fixed 12 rows; `ui-accent`/`ui-font` are config-file only. No chapters
  menu, speed menu, A-B loop or loop-mode UI yet (the study line loop is separate).
- Tracks panel has Audio/Subtitles tabs and an `Off` row, but no chapters tab and no explicit
  secondary-track picker (dual subtitles auto-pick the first non-primary subtitle track).
- Study panel has no fuzzy/regex search, OCR or embedded-stream extraction (sidecar full-file
  search + live capture only); result list capped at 50.
- Small viewports shrink the responsive scale (including below the comfort floor via the fit
  guard), so buttons/text/hit areas can be below accessible minimum sizes; there is no
  minimum-window-size enforcement.
- If `blood-lint.json` carries an `unwired_export` allowance, it is for public helper APIs; the
  controller is wired into the runtime. See `docs/MPV_API.md`/lint config for the current
  allowance status.
