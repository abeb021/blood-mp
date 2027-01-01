# Runtime: player, overlay, input and main wiring

This is the integration layer that turns the pure controller into a running libmpv media player:

```
src/main.blood       CLI parse, config load, theme mapping, exit codes, provide { mpv.Lib, std.Unsafe }
src/cli.blood        pure CLI parsing (UTF-8 + raw bytes), help/version, denied-option policy
src/config.blood     pure config.conf parsing/getters, comments-preserving save, paths
src/player.blood     options, open/load, property mapping, actions, event loop, settings/reload,
                     study, resume, prompts, loop, window title, raw paths
src/overlay.blood    changed-only osd-overlay synchronization
src/input.blood      input sections (mouse/keys/text), key-binding decoding, JSON parsers
src/mpv.blood        own direct libmpv FFI (only module with raw FFI)
src/controller.blood pure UI state/layout/hit-test/ASS
src/themes.blood     built-in theme palettes
src/library.blood    paths/URLs, natural sort, directory scan, M3U, resume store
src/subtitles.blood  SRT/VTT/ASS/SSA parsing, sidecar discovery, cue search, replay timing
src/mpris.blood      pure-Blood D-Bus/MPRIS 2.2 + ScreenSaver inhibit
```

Only `src/mpv.blood` touches raw pointers/FFI. Everything above it uses owned Blood values,
typed events and the `mpv.Player` wrapper (which stays linear and is closed by `main` with
`defer mpv.Player.close(move p)`).

## `src/input.blood`

Pure builders and decoders:

- Sections: `MOUSE_SECTION` (`blood-mp-mouse`), `KEYS_SECTION` (`blood-mp-keys`) and
  `TEXT_SECTION` (`blood-mp-text`). Every binding uses
  `script-binding <client-name>/<binding>` (the client name comes from `mpv.Player.client_name`,
  observed as `main` on mpv 0.42).
- Mouse bindings:
  - `press`: `MBTN_LEFT` (press/release through the same binding with state `dm-`/`um-`/`pm-`
    and canceled `uc` states; a click over empty video toggles pause on release).
  - `zoom`: `MBTN_LEFT_DBL` (fullscreen).
  - `up`/`down`: `WHEEL_UP`/`WHEEL_DOWN` (volume over bar/mute/volume; panel scroll over an open
    panel).
  - `zoom_in`/`zoom_out`: `Ctrl+WHEEL_UP`/`Ctrl+WHEEL_DOWN` (picture zoom; plain wheel over empty video also zooms via `controller.wheel`).
  - `close`: `ESC` and `MBTN_RIGHT`.
- Keyboard bindings (`keys_body`): `SPACE`, `k`/`K`, `LEFT`/`RIGHT`, `HOME`/`END`, `UP`/`DOWN`,
  `m`/`M`, `f`/`F`/`F11`, `q`/`Q`, `n`/`N`/`p`/`P`/`>`/`<`, `l`/`L`, `[`/`]`, `v`/`V`,
  `j`/`J`, `a`/`A`, `+`/`=`/`KP_ADD`, `-`/`_`/`KP_SUBTRACT`, `z`/`Z`, `F2`/`F3`/`F4`, `o`/`O`,
  `ENTER`, `PGUP`, `PGDWN`, `BS`, `Alt+LEFT`, `Alt+RIGHT`, `r`/`R`, `Ctrl+v`/`Ctrl+V` (paste); plus
  `TAB` in `menu_body`. mpv key names are canonical (`PGDWN`/`BS`, not `PGDN`/`BACKSPACE`).
- Text bindings (`TEXT_SECTION`, `text_body`): `ANY_UNICODE` accepts printable characters from
  mpv in the open prompt, study search and inline settings editing. Explicit keys include ASCII
  letters, digits, space, punctuation needed for paths/URLs/search
  (`.,-_/:?=&%+@#~'\"()[]{};!*\\`), `ENTER`, `BS`, `Ctrl+v`/`Ctrl+V` (`PASTE_BINDING = "paste"`),
  and navigation keys `UP`, `DOWN`, `PGUP`, `PGDWN`, `F2`, `F3`, `F4`. `ESC` is deliberately
  handled by the mouse/close binding so it cancels/closes instead of typing.
- Builders: `press_body`, `zoom_body`, `wheel_body`, `zoom_wheel_body`, `close_body`,
  `key_body`, `menu_body`, `mouse_body`, `keys_body`, `text_body`; commands
  `define_section_command`, `text_section_command`, `enable_section_command`,
  `disable_section_command` (all return `Vec<str>` for `Player.command`).
- `decode_message(args)` decodes mpv's `["key-binding", name, state, key, text, scale?, arg?]`
  client messages into `KeyEvent { name, phase, state, key, text, scale, mouse, canceled }`
  with `pressed()`, `released()`, `repeated()`. `KeyPhase` is
  `Down`/`Up`/`Repeat`/`Press`/`Unknown`. Handles the 5-argument form from libmpv 0.37–0.39
  (scale defaults to `1.0`), the 6-argument synthetic form (scale at index 5) and the
  7-argument 0.40+ form (extra arg ignored); non-`key-binding`/short messages return `None`.
- JSON parsers (via `std.json.Cursor`, zero-copy over `std.bytes.of_str`):
  - `parse_mouse_pos`: `{"x":..,"y":..,"hover":bool}` (also accepts `hovered`). Missing fields
    default to `hovered=false`, `x=y=-1`.
  - `parse_osd_dimensions`: `{"w":..,"h":..,...}`.
  - `parse_playlist`: array of objects; label is `title` when non-empty, else `filename`;
    malformed/trailing garbage/non-array gives `None`. At most 2000 entries and labels capped at
    1024 bytes (`cap_text` is UTF-8-safe).

## `src/overlay.blood`

`Overlay` tracks `shown`, `last_ass` and `last_res_y`. `Overlay.plan` is pure
(`Skip`/`Send`/`Clear`): empty ASS clears only once if something was shown; identical ASS at the
same PlayResY is skipped; a hidden controller clears the overlay with `format: none`.
`Overlay.apply` calls `mpv.Player.overlay` and only updates remembered state on success;
failures return `OverlayStatus.Failed(code)` and leave the previous state so the next tick can
retry. `Overlay.sync(p, state)` computes `state.draw()` and `res_y_for(state)` (rounded `state.h`
clamped to 100000, 0 when unusable).

## `src/player.blood`

### Options and opening

Option application order:

1. `mpv.Player.open` safe defaults: `config=no`, `load-scripts=no`, `ytdl=no`,
   `tls-verify=yes`.
2. Built-in player defaults (`build_options`): `vo=gpu-next`, `hwdec=auto-safe`, `gpu-api=opengl`
   (Linux; override with `mpv.conf` or CLI `--gpu-api=vulkan`), `cscale=bilinear`,
   `osc=no`,
   `osd-bar=no`, `osd-on-seek=no`, `idle=once`, `force-window=yes` (always, including audio-only
   and no-input idle), `wayland-app-id=blood-mp`, `x11-name=blood-mp`, `terminal=no`,
   `input-terminal=no`, `input-default-bindings=yes`, `input-vo-keyboard=yes`,
   `drag-and-drop=auto`, `auto-window-resize=no`, `keepaspect-window=no`, `title=blood-mp`.
   (`input-builtin-drag-and-drop` is not passed: it exists only in mpv 0.42 and the built-in
   handler is always on in 0.37–0.41.)
3. Validated `mpv.conf` options, if present: blood-mp parses and validates the file itself
   (profiles/sections ignored; unsafe options such as scripts, ytdl, config/input loading,
   IPC/log files and `tls-verify` weakenings cause the file to be ignored with a warning).
   `input.conf` is **not** loaded.
4. CLI pass-through options in command-line order, including aliases `--sub-file`,
   `--audio-file`, `--external-file`, `--cover-art-file` and `--glsl-shader` and their list
   bases. List options are removed from the pre-init option set and applied after initialize via
   `change-list <base> append` so repeated entries accumulate.

Later scalar options win, so CLI options override `mpv.conf` and built-in defaults (for example
`--vo=null --ao=null` stays effective in headless runs). On Linux with effective `gpu-api=opengl`
the runtime also applies `wayland-internal-vsync=no` after init (runtime-probed via
`option-info/.../type`, with a `wayland-disable-vsync=yes` fallback for libmpv 0.37) unless the
user overrides it; on other GPU APIs or non-Linux it is not applied. `open` wraps `open_raw` (which takes raw
`std.bytes.Bytes` inputs): after opening and applying list options it registers the pre-load
observations (playback state and `track-list`, `path`, `metadata`, `media-title`, playlist), then
installs the mouse and keys sections, then loads the first input with `loadfile <input> replace`
and later ones with `loadfile <input> append`. For media input the remaining interactive/UI
observations are deferred (`Session.observes_pending`) until `Loaded`, so they stay off the
pre-loadfile startup path; an idle player (no inputs) installs them immediately. The text input
section is defined on demand the first time a prompt, study search or inline settings edit needs
it (and enabled/disabled on changes). Inputs that are valid UTF-8 use `Player.command`;
non-UTF-8 Linux paths are passed verbatim with `Player.command_bytes`. No inputs leaves mpv idle
with `force-window=yes`; `idle=once` exits after the playlist finishes. Setup/command failures
close the handle and return `PlayerError { code, text }`.

### Observed properties

`OBSERVED` has 29 tokens (tokens 1–22 are mandatory: a failed observation there aborts open;
tokens 23–29 are observational extras that tolerate older/unavailable properties). Playback-state
and playlist/media identity tokens are installed before `loadfile`; the remaining interactive/UI
observations are installed for idle players at open and deferred until `Loaded` for media inputs:

| Token | Property | Format | Controller / session effect |
| --- | --- | --- | --- |
| 1 | `time-pos` | double | `time_pos` (clamped ≥ 0) |
| 2 | `duration` | double | `duration` (≤ 0/unknown -> 0) |
| 3 | `pause` | string (`yes`/`no`) | `paused` |
| 4 | `mute` | string | `muted` |
| 5 | `volume` | double | `volume` |
| 6 | `media-title` | string | `title` (capped 2048 bytes) and window title update |
| 7 | `mouse-pos` | string JSON | `x`, `y`, `hovered` (`leave()` when not hovered); valid hovered motion counts as activity |
| 8 | `osd-dimensions` | string JSON | `w`, `h` |
| 9 | `fullscreen` | string | `fullscreen` |
| 10 | `paused-for-cache` | string | `buffering` (clears percent when off) |
| 11 | `cache-buffering-state` | double | `buffering_percent` (0..100) |
| 12 | `playlist-count` | double | `playlist_count` (round, ≥ 0) |
| 13 | `playlist-pos` | double | `playlist_index` (clamped) |
| 14 | `playlist` | string JSON | `playlist` row labels (capped) |
| 15 | `speed` | double | `speed` (invalid/≤0 -> 1) |
| 16 | `sub-visibility` | string | `Session.sub_visible` / `State.sub_visible`, subtitle `Off` row sync |
| 17 | `video-zoom` | double | `zoom` (clamped -10..10) |
| 18 | `touch-pos/count` | double | `Session.touch_count` (2+ cancels touch click) |
| 19–22 | `touch-pos/0/x`, `0/y`, `1/x`, `1/y` | double | pinch distance → `pending_zoom` |
| 23 | `track-list` | string JSON | `audio_tracks`, `sub_tracks`, `audio_only` (via `parse_track_list`) |
| 24 | `path` | string | `Session.media_path` / `media_pending` (see media path handling) |
| 25 | `sub-delay` | double | `sub_delay` (clamped -10..10) and delay badge |
| 26 | `sub-text` | string | live subtitle capture into study cues |
| 27 | `sub-start` | double | live cue start timing |
| 28 | `sub-end` | double | live cue end timing |

Metadata observed from media/playlist is bounded: `media-title` is capped at 2048 bytes,
playlist rows at 2000 entries with labels capped at 1024 bytes, track labels capped at 128 bytes
(UTF-8-safe truncation). Pure mapping helpers `apply_text`, `apply_number`, `apply_unset` mutate a
`controller.State` and return whether anything changed; `handle_text`, `handle_number`,
`handle_unset` add session-specific handling.

Media path handling: `TOK_PATH` sets `media_pending` when the path changes; `Loaded` reads mpv's
`path` property directly and compares against `Session.media_path`; `process_media_path` resets
study state/loop, clears the resume prompt, loads sidecar cues for the new path, touches activity
(unless the session is still startup-hidden) and marks the UI dirty. The runtime uses
`defer_media_path` instead, which defers the sidecar directory scan (`cues_deferred`) until the
first non-empty `sub-text` event or the study panel is opened (`ensure_media_cues`);
`process_media_path` remains the eager API. `Loaded` also clears idle, syncs secondary
subtitles, checks the resume prompt, and marks urgent redraw.

### Touch and zoom

Two touch points (`touch-pos/count >= 2` with both points' x/y known) are tracked as a pinch: the
distance between fingers is compared on every update, `log2(new_dist / old_dist)` is clamped to
±0.5 per sample and queued in `Session.pending_zoom`; the loop flushes it as `Action.ZoomBy`
(`add video-zoom ±value`) after each property event. `pinch_zoom_delta` is the pure helper. A
second finger calls `controller.cancel_press` so the touch-emulated left click cannot toggle pause
during a pinch. `video-zoom` observations keep `State.zoom` in sync and the controller shows a
percentage badge when zoom is not 100%. Touchpad pinch is not exposed by mpv; Ctrl+wheel /
two-finger scroll drives zoom on touchpads.

### Actions → commands and runtime handling

`command_for(action)` is the pure action→mpv-command mapping; `Session.execute` first applies
the UI-local part (`State.apply`) and then runs either custom runtime handling or `command_for`:

| Action | Command / runtime effect |
| --- | --- |
| `TogglePause` | `cycle pause` |
| `SeekTo(t)` | `seek <t> absolute+exact` (clamped ≥ 0); non-finite -> none |
| `SeekBy(d)` | `seek <d> relative+exact` |
| `SetVolume(v)` | `set volume <v>` (clamped 0..100) |
| `VolumeBy(d)` | `add volume <d>` |
| `ToggleMute` | `cycle mute` |
| `ToggleFullscreen` | `cycle fullscreen` |
| `Next` / `Previous` | `playlist-next` / `playlist-prev` |
| `PlaylistPlay(i)` | `playlist-play-index <i>` (state selects index, closes menu) |
| `SpeedBy(d)` | `add speed <d>` |
| `ToggleSubtitles` | state toggles `sub_visible` + Off-row sync, then `cycle sub-visibility` |
| `NextSubtitle` / `NextAudio` | `cycle sub` / `cycle audio` |
| `ZoomBy(d)` / `ZoomReset` | `add video-zoom <d>` / `set video-zoom 0` |
| `Quit` | `quit`, session exits with `Outcome.Ok` |
| `PlaylistMove(d)` / `PlaylistPage(d)` | UI selection only (`State.apply`), bounded by playlist count; page = `theme.panel_rows_max` (min 1) |
| `OpenMenu(target)` | closes other panels, opens playlist/settings/tracks/study; settings opens on the root page with row 0; playlist selection resets to current index; study refreshes results |
| `CloseMenu` | closes all dismissible panels |
| `PromptOpen` | closes panels/resume prompt, opens open prompt with empty text, enables text section |
| `PromptCancel` | clears prompt (text section restored on next sync) |
| `PromptSubmit(text)` | runtime `prompt_submit_runtime` (see below); prompt is closed by `State.apply` first |
| `ApplySetting(key, value)` | runtime `apply_setting_runtime` (canonicalize, update config/state/mpv, sync secondary subtitles, persist to `config.conf`); error -> error pill. `ui-scale` is special: applies live and updates in-memory config, but defers disk persistence until `ScaleKeep` |
| `ScaleKeep` | UI-only + persists the pending `ui-scale` to `config.conf`; clears confirmation |
| `ScaleRevert` | UI-only restores the previous scale (`State.apply`) and runtime persists the restored value; clears confirmation |
| `SettingsMove(d)` | UI selection on the current settings page (root 3 categories or sub-page rows) |
| `SettingsEnter(cat)` | UI-only: from the settings root opens sub-page `cat + 1` and resets selection to row 0 |
| `SettingsBack` | UI-only: from a sub-page returns to the root with that category selected; root `ESC` closes settings |
| `SettingsEdit(global)` | UI-only: opens inline editing for a non-toggle setting (prefills `settings_edit_text`, enables the text section) |
| `SettingsEditCancel` | UI-only: cancels inline editing without applying |
| `SettingsEditReject` | UI-only: marks inline edit invalid when `ENTER` fails `settings_edit_canonical` |
| `TracksMove(d)` | UI selection in current tab |
| `TracksTab(d)` | UI tab switch/selection (`<0` decrements, `>=0` selects/clamps 0..1; changing tab resets selection) |
| `TrackPick(tab, id)` | runtime sets `aid`/`sid` (`no` for -1), updates selected flags, closes tracks panel, re-syncs secondary subtitle; errors -> pill |
| `StudyMove(d)` | UI study result selection |
| `StudyJump(t)` | runtime closes study panel, seeks to `t` exact, updates `time_pos` |
| `StudyReplay` | runtime seeks to `max(0, cue.start - 0.25)`, unpauses if paused, latches loop cue when looping |
| `StudyToggleLoop` | toggles `study_loop_line`; latches current study cue when turning on, clears latch when off |
| `ResumeAccept(t)` | runtime seeks to `t` exact, unpauses, updates stored resume entry if present |
| `ResumeDismiss` | runtime unpauses and clears the current media's resume entry |

Non-finite seek/volume values produce no command. Numbers are formatted with `format_number`
(fixed 3 decimals, trailing zeros trimmed; `0` for `-0`/non-finite). Failed commands set
`Session.last_error` and the in-window `State.error` pill instead of failing silently; a
successful command clears both.

### Configuration, live reload and persistence

`Session.configure(cfg, config_text, config_path, resume_path, home)` stores the parsed config
snapshot, last known-good text, config path (None with `--no-config`), resume path and home
directory, and calls `blood_mp.apply_config_state(state, cfg)` which populates:

- `theme` via `theme_from_config` (`ui-style` palette + `ui-scale` 0.5–2.0, `ui-accent` RGB,
  `ui-hide-delay` 0–3600, `ui-fade` 0–10, `ui-font`) and `state.look_name`;
- `visibility` (`auto`/`always`/`never`, default `auto`), `hide_previous`, `hide_next`,
  `hide_volume`;
- `sub_font_size` (0–200), `sub_background`, `sub_secondary`, `sub_delay` (-10..10).

`apply_config_props(p, cfg)` applies mpv properties derived from `sub-*`/`osd-*` entries:
`sub-background` maps to `sub-back-color` + `sub-border-style`, `sub-font-size` 0 maps to 38,
`sub-delay` clamps ±10, `sub-secondary` is handled by track selection, and other `sub-*`/`osd-*`
keys are passed verbatim; unknown mpv properties are ignored (successful count returned).

Persistence: `Session.persist_setting(key, value)` canonicalizes via `canonical_setting`
(allowed keys: `ui-style`, `ui-visibility`, `ui-scale`, `ui-hide-delay`, `ui-fade`, `ui-font`,
`ui-accent`, `ui-hide-previous/next/volume`, `sub-background`, `sub-secondary`, `sub-font-size`,
`sub-delay`), updates `config.conf` through `Config.set_key` (comments preserved), creates parent
directories, writes via `Config.save`, updates `config_text`/`config_last_read` and reparses
`config`. With no config path it returns `""` (applies in-session only). Failures return a
message that `apply_setting_runtime` surfaces in the error pill. `apply_setting_runtime` also
updates the live state/theme/mpv properties immediately and re-syncs `secondary-sid` for
`sub-secondary` (showing `No second subtitle track` when unavailable).

Live reload: every `CONFIG_POLL_NS` = 750 ms (and adapted into `wait_timeout`), if
`last_config_check_ns` is set, `maybe_reload_config` re-reads `config.conf` and compares text to
`config_last_read`. On change:

- valid parse: resets pseudo-properties that disappeared from the old config (`sub-delay=0`,
  `sub-font-size=38`, `sub-background=no`), calls `apply_config_state` and `apply_config_props`,
  re-syncs secondary subtitles, clears prior `Config` errors, stores the new config and marks
  dirty;
- parse error: keeps the previous config/state, sets `last_error = "Config reload failed: ..."`
  and error pill `Config error: <message>`;
- read failure (file exists but unreadable): sets `Config reload failed: cannot read <path>` /
  pill `Config error: cannot read <basename>`;
- missing file: treated as empty text (defaults), clearing config errors.

Editing `mpv.conf` is not live-reloaded. Config polling stops when there is no config path
(`--no-config`).

### Text section wiring

`State.text_active()` is true while the open prompt (`prompt_kind != None`), the dialogue study
panel (`study_open`) or inline settings editing (`settings_editing`) is active. After every
executed action, `sync_text_section` compares that with `Session.text_section_on`: when text
becomes active it sends `disable-section blood-mp-keys` + `enable-section blood-mp-text`; when
it becomes inactive it disables the text section and re-enables the keys section. The mouse
section stays enabled throughout (so clicks and `Esc`/right-click keep working).

`TEXT_BINDING` events on press/repeat:

- `ENTER` -> `controller.key_action(state, "ENTER")` and execute;
- `UP`/`DOWN`/`PGUP`/`PGDWN`/`F2`/`F3`/`F4` -> `key_action` and execute;
- `BS` -> `State.text_backspace()`; refresh study results if study is open, else mark dirty;
- any other key with non-empty `ev.text` (including `ANY_UNICODE` characters outside the
  explicit ASCII bindings) -> `State.text_append(ev.text)`; refresh study if open, else mark
  dirty.

`PASTE_BINDING` (`Ctrl+v`/`Ctrl+V`) on press calls `read_clipboard(p)` and
`Session.handle_paste(p, text)`. `read_clipboard` requests `update-clipboard text 2000` through
mpv's clipboard bridge (Wayland data-control/vo, X11, macOS or Windows backend) and reads
`clipboard/text`; newer libmpv builds with clipboard support return the text, while older builds
without the command/property yield `""` and paste is a no-op. `State.text_paste` sanitizes the
text (collapse CR/LF/TAB and space runs, trim ends, cap at 2048 UTF-8 bytes on a codepoint
boundary) and appends to the active prompt, study query or inline settings field (refreshing
study results or marking dirty). When no text field is active, `handle_paste` executes
`PromptOpen` first and fills the prompt with the sanitized clipboard text, so `Ctrl+V` on the
idle screen or during playback
opens a prefilled prompt for a copied path/URL; whitespace-only pastes do nothing.

`KEY_BINDING` events while text is active use the same routing for those special keys. `ESC`
arrives through the close binding: `key_action("ESC")` returns `PromptCancel` for a prompt or
`CloseMenu` for study (etc.), which `Session.execute` applies, and `sync_text_section` restores
the keys section. A blank prompt submission emits nothing (`key_action` returns `None`).

### Dialogue study and live subtitle capture

Study state lives in `Session` (`cues`, `cues_from_sidecar`, `sidecar_name`, live-capture fields,
`last_live_cue`, `loop_cue`) and `controller.State` (`study_open`, `study_query`,
`study_results`, `study_index`, `study_loop_line`, `study_status`).

- `refresh_study` runs `subtitles.search(cues, query, 50)` and fills `study_results` as
  `controller.StudyRow { start, end, text }` (`start`/`end` used for jump/replay/loop), resets
  `study_index = 0`, and sets `study_status`: `No matches for "<q>"`, `N matches`,
  `No subtitle lines available`, `Loaded N lines from <file>`, or `Captured N live lines`.
- `load_media_cues(path)` clears cues/study source/live fields and loop state. For local paths
  (`is_resumable_path`) it lists the media directory and uses `subtitles.load_sidecar` (first
  candidate with cues); on success it sets `cues_from_sidecar`, records the chosen sidecar name
  and status. Otherwise status is `No sidecar subtitles (.srt/.ass) — playing lines are captured
  live` (also used for non-local/empty paths). `defer_media_cues(path)` resets the same fields
  and marks the scan pending; `ensure_media_cues` runs the scan on demand without changing the
  final cue state.
- Live capture: `handle_sub_text` cleans/caps `sub-text` (512 bytes), ignores duplicate active
  text, creates a cue from `sub-start`/`sub-end` (or `time-pos` fallback), and appends via
  `append_live_cue` when there is no sidecar (dedup: same text within 50 ms; cap
  `MAX_CUES=5000`, oldest removed). `update_live_cue_times` follows `sub-start`/`sub-end` events
  for the active cue; empty/unset `sub-text` finalizes it (`finish_live_cue`). When study is open,
  appending refreshes results; otherwise status is updated to `Captured N live lines`.
- `current_study_cue`: selected study result if the study panel has results; otherwise the cue
  containing `time_pos`; otherwise the latest cue started before `time_pos`; otherwise the active
  or last live cue.
- `study_jump_runtime`: closes study, runs `seek <t> absolute+exact`, updates `time_pos`.
- `study_replay_runtime`: uses `loop_restart_time(cue)` = `max(0, cue.start - 0.25)`, seeks
  exact, unpauses if paused, and latches `loop_cue` when looping.
- `study_toggle_loop_runtime`: when `study_loop_line` is on and no cue is latched, latches
  `current_study_cue`; when off, clears `loop_cue`.
- `enforce_loop` runs every loop tick and after property events: if `study_loop_line` is on and
  `time_pos > cue.end + 0.25` or `< cue.start - 1.0`, it seeks back to the replay start
  (`loop_should_restart`, `loop_restart_time`).
- Changing path (`process_media_path`) resets study state and closes the panel; reloading the
  same path in `Loaded` also closes study and clears loop state.

### Open prompt

`PromptOpen` opens the prompt with empty text (a `Ctrl+V` paste outside a text field opens it
prefilled instead). On `PromptSubmit(raw)` the runtime trims the input; blank input returns no
error (prompt already closed). Then:

- `library.is_url(text)` (known schemes `http`, `https`, `rtsp`, `rtmp(s)`, `ftp`, `sftp`,
  `smb`, `file`, `mms(h)`, `magnet:?`; case-insensitive) -> `loadfile <url> replace`;
- otherwise `library.expand_path(text, home)` expands `~` / `~/...`, then `std.sys.Fs.stat`:
  - missing -> error `Not found: <path>`;
  - directory -> `library.scan_media_dir` (regular, non-hidden, recognized media extensions
    directly inside, natural-sorted); empty -> `No media files in folder`; otherwise load entries
    with `loadfile replace` / `append` (cap 5000 entries);
  - file with a playlist extension (`.m3u`, `.m3u8`, `.pls`; `library.is_playlist_path`) ->
    `library.load_playlist` (bounded 4 MiB, relative paths resolved against playlist directory,
    `#EXTINF` titles parsed, cap 5000); unreadable/malformed -> `Cannot read playlist: <name>`;
    empty -> `No media files in playlist`; otherwise load entries;
  - any other file -> `loadfile <path> replace`.

Errors go through `Session.last_error` / `State.error` (error pill) and stderr on exit.

### Playlist, tracks, idle, compact audio and window title

- **Playlist:** `playlist-count/pos/playlist` observations update controller state. Opening the
  playlist panel resets `playlist_selected` to the current index; `PlaylistMove/Page` change
  selection; `PlaylistPlay(i)` runs `playlist-play-index <i>` and closes the panel. `Enter` plays
  the selected row; clicking a row does the same. Wheel over the open panel emits `PlaylistMove`.
  `playlist_selected` follows `playlist_index` only while the panel is closed.
- **Tracks:** `parse_track_list` produces `TrackInfo` entries (id/type/title/lang/codec/selected/
  external/albumart/image) and flags `has_video` (excluding albumart/image), `has_audio`,
  `has_sub`. `audio_track_items` labels tracks from title, then `lang (codec)`, then lang, then
  codec, then `Audio N`, capped at 128 bytes. `subtitle_track_items` returns `[]` when there are
  no subtitle tracks; otherwise an `Off` row (`id=-1`, selected when hidden or none selected)
  followed by each subtitle track. `is_audio_only_list` is true when there is at least one track
  and no real video track; this drives the compact audio card. `pick_track_runtime` sets `aid`
  or `sid` (`no` for -1), updates selected flags/Off-row sync, closes the tracks panel, and
  re-syncs secondary subtitles for subtitle picks.
- **Dual subtitles:** `secondary_subtitle_id` picks the first subtitle track (`id >= 0`) whose id
  differs from the selected primary subtitle id, or -1. `sync_secondary_subtitle` sets mpv
  `secondary-sid` to that id when `sub_secondary` is on (or `no` when off); if no second track
  exists it sets `no` and returns `No second subtitle track`, which becomes `last_error`/error
  pill until cleared. Sync runs after track-list changes, subtitle picks, settings changes,
  config reload and `Loaded`.
- **Idle:** `Session.new` starts with `state.idle = true` (no inputs). When CLI media inputs are
  supplied, `main` calls `Session.start_loading`: it clears idle, hides the controls, and marks
  `startup_hidden` so the first file load does not flash the idle card or send an overlay before
  any input; `Loaded` keeps that state until real activity or a modal state wakes it, and
  `Ended(Finished)` sets idle again only when there is no next playlist entry. In the idle state
  the controller shows a centered card (no bar), empty-video clicks do not toggle pause, and the
  `Open…` button/`o` opens the prompt. Idle is always modal (kept visible independent of
  auto-hide/visibility, unless explicitly hidden).
- **Compact audio:** `audio_only` is set from `track-list`; the controller draws a centered card
  (title, time, seek bar, full controls) instead of the bottom bar. Window creation still uses
  `force-window=yes`.
- **Window title:** `window_title(media_title)` replaces control characters (< 0x20 and 0x7f) with
  spaces, lossy-converts to UTF-8, trims, caps the source at 200 bytes, trims again, and returns
  `<title> — blood-mp` (em dash) or `blood-mp` when empty. `apply_window_title` sets mpv's
  `title` property only when the composed title changes; called on `media-title` text/unset
  events.

### Resume store

Path resolution (`main.resume_path_from_os`, with `main.resume_path_from` keeping Linux/XDG
behavior): on Linux, `${XDG_STATE_HOME}/blood-mp/resume.tsv` when `XDG_STATE_HOME` is non-empty
and absolute, else `$HOME/.local/state/blood-mp/resume.tsv` when `HOME` is non-empty; on macOS,
`~/Library/Application Support/blood-mp/resume.tsv`; on Windows, `%LOCALAPPDATA%\blood-mp\resume.tsv`
(falling back to `%USERPROFILE%\AppData\Local\blood-mp\resume.tsv`). Otherwise none. `library`
serializes/parses a bounded TSV (escaped keys, max 200 entries, key max 4096 bytes, file read cap
2 MiB); `upsert_resume` updates by trimmed key and keeps most-recent order.

- Only local resumable paths are stored: `is_resumable_path` excludes empty paths, `-`, known
  URLs (`library.is_url`) and anything containing `://` (covers `av://`/pseudo paths).
- **Prompt:** after `Loaded` for resumable media, `maybe_prompt_resume` checks the store once per
  path transition (`resume_prompted_key`). If an entry satisfies `should_prompt_resume(pos, dur)`
  — `pos > 5.0` s, and if duration is known `pos < dur - 2.0` and `dur > pos + 5.0` — it pauses
  mpv (`set pause yes`), sets `resume_prompt`, `resume_position`, `resume_duration`, touches
  activity and marks dirty. The controller shows `Continue from <m:ss>?` with Resume/Start over.
  `ResumeAccept` seeks to the saved position, unpauses, updates the entry's position and duration
  and rewrites the store; `ResumeDismiss` unpauses and removes the entry. `Esc` dismisses the
  prompt.
- **Save:** `save_resume(now, force)` skips non-resumable media. Without `force`, it runs at most
  every 5 s (`RESUME_SAVE_INTERVAL_NS`) and skips while paused or idle. `resume_progress`:
  - `Clear` when position ≥ `duration - 3.0` s (known duration);
  - `Save` when position ≥ 5.0 s and (duration unknown or position < duration - 3.0);
  - `Skip` otherwise.
  Save upserts `{key: resume_key(path), position, duration, updated: wall-clock seconds}` and
  writes the store (creating the parent directory). Clear removes the entry if present. The loop
  calls it non-forced every tick (throttled); `Ended` calls it forced (and `Finished` then clears
  the entry for the finished media); final exit forces one last save. Write failures set
  `last_error = "Cannot save resume state: <path>"` and attempt to create the directory.
- URLs, stdin and pseudo inputs never prompt or save.

### Input handling in the loop

`Session.handle_message` decodes `key-binding` messages and dispatches:

- **Close** (`ESC`/`MBTN_RIGHT`): on press, `key_action("ESC")`; if it yields `CloseMenu`,
  `PromptCancel` or `ResumeDismiss`, touch activity and execute it (closing the topmost panel,
  cancelling prompt, or dismissing resume). Otherwise hide the controller explicitly
  (`State.hide`, `hidden_by_user = true`, re-anchor `last_activity_ns`, mark dirty); the hide is
  not fresh activity and releases do not wake controls.
- **Mouse press/release** (`press`): before press/release, read `mouse-pos` directly
  (`refresh_pointer`) because property events can lag key messages. On press: canceled states
  call `cancel_press`; otherwise if hidden call `State.show()` first so hit-testing works on the
  first click, then `controller.press` and execute any returned action (seek/volume drags stay
  held). On release: `controller.release` emits `SeekTo`/`SetVolume` for drags or `TogglePause`
  for a click that started over empty video; canceled states cancel the press.
- **Double click** (`zoom`): toggle fullscreen.
- **Wheel** (`up`/`down`): on press/repeat, show controls if hidden, then `controller.wheel(x, y,
  ±scale)` (scale defaults 1). Volume over `Bar`/`Mute`/`Volume`/`Title`; panel selection over
  `Row`/`Panel`/`SettingRow`/`TrackRow`/`TrackTab`/`StudyRow`; over empty video it emits
  `ZoomBy(±0.15 * scale)` so two-finger touchpad scrolling zooms; ignored over seek/buttons.
- **Ctrl+wheel** (`zoom_in`/`zoom_out`): `ZoomBy(±0.15 * scale)`.
- **Menu** (`TAB`): `key_action("TAB")` toggles playlist panel.
- **Key** (`key`): `key_action(state, ev.key)` when text is not active; when text is active,
  special keys route as described above (`ESC` arrives through close). In the settings panel the
  root page opens categories with `RIGHT`/`ENTER`, sub-pages adjust rows with
  `LEFT`/`RIGHT`/`ENTER`, and `ESC` (`close` binding) executes `SettingsBack` before closing the
  panel or hiding the controls. While `scale_confirm` is active, `ESC`/`LEFT` emit
  `ScaleRevert` and `ENTER`/`RIGHT` emit `ScaleKeep` (other keys ignored; the close binding
  executes `.ScaleRevert` instead of hiding). The run loop caps its wait at 0.1 s while the
  countdown is active, `Session.advance` ticks `scale_confirm_left` and marks rendered seconds
  dirty, and when it reaches 0 sets `pending_scale_revert`; the run loop then executes
  `ScaleRevert` and persists the restored scale before the next overlay sync. Clicking a
  segmented choice emits its `ApplySetting` directly;
  pressing a slider sets `state.pressed = SettingSlider(global)` and release emits
  `ApplySetting` from the pointer fraction (snapped to the row's step). Clicking a value row
  (or `ENTER` on it) emits `SettingsEdit`; while
  `settings_editing` is true the text input section is active, printable characters/Backspace/
  paste edit `settings_edit_text` (first character replaces the fresh prefill), `ENTER` returns
  `ApplySetting` with the canonical value or `SettingsEditReject` (invalid, stays editing), and
  `ESC` arrives through `close` and executes `SettingsEditCancel`.
- **Text** (`text`): as described above.
- **Paste** (`paste`, `Ctrl+v`/`Ctrl+V`): when a text field is active, sanitize and append the
  clipboard text via `State.text_paste`; otherwise open the prompt prefilled via
  `Session.handle_paste` (`read_clipboard` uses mpv's `update-clipboard`/`clipboard/text`).
- **Title marquee:** `sync_overlay` re-evaluates `State.title_marquee_active`; while it is true
  the run loop wakes at the 33 ms `FADE_TICK_SECONDS` cadence, `Session.advance` advances
  `State.title_phase`, and the two clipped title copies move left linearly inside the slot by
  `phase * speed mod (text_width + gap)`, so the repeated copy takes over seamlessly at the wrap
  with no end stop or jump. Changing the title or hiding the controls resets the phase; fitting
  titles never schedule extra ticks.
- All input except the explicit hide path calls `Session.touch(now_ns)` (clears
  `hidden_by_user`); mouse movement over the window (`mouse-pos` hovered with valid
  coordinates) also counts as activity. Drag-and-drop is mpv's built-in handler
  (`drag-and-drop=auto`); dropped files replace the playlist and observations update the panel.

Controller key semantics are documented in [`CONTROLLER.md`](CONTROLLER.md#input-and-actions).
In short: `Space`/`k` pause, arrows seek/volume or panel navigation depending on context,
`Home`/`End`, `m`, `f`/`F`/`F11`, `[`/`]`, zoom keys, `v`/`j`/`a`, `n`/`p`/`<`/`>`, playlist
`Tab`/`l`/`PgUp`/`PgDn`/`Enter`, `F2`/`F3`/`F4`, `o`, `Enter`, `r`, `Alt+Left`/`Alt+Right`
(subtitle delay ∓0.1 s), `Esc`, `q`, `BS`.

### Event loop, visibility and rendering

`run(p, mut session)` uses `std.sys.Clock.now()` for monotonic time. Setup: seed
`last_activity_ns` (unless startup-hidden), set `last_config_check_ns` when a config path exists,
prime the overlay (kept hidden for file-launched startup), then loop (the resume store loads
lazily when a prompt check or save needs it):

1. Compute `now`/`dt`; call `maybe_reload_config`, `save_resume(now, false)`, `enforce_loop`.
2. Compute `want_visible = Session.want_visible(now)`:
   - `hidden_by_user` (explicit Esc/right-click hide) always wins until fresh activity clears it;
   - `ui-visibility=never` -> only modal UI (prompt, resume prompt, playlist/settings/tracks/study
     panels, idle screen, non-empty error pill);
   - `ui-visibility=always` -> visible unless explicitly hidden;
   - `auto` (default): visible while a panel/prompt/resume/idle is open, a drag is held, pointer
     hovers a control, paused, buffering, or an error pill is shown; otherwise visible for
     `theme.hide_delay` seconds after the last activity. A file-launched session starts hidden
     (`startup_hidden`) until activity or one of those modal/active states wakes it; `touch`
     clears the flag.
3. `Session.advance(dt, want_visible)` animates `state.fade` (`ui-fade=0` snaps), marking dirty
   only when visibility/fade changes.
4. `sync_overlay`: skip when not dirty; skip drawing when hidden and already cleared; draw/send
   when due. `render_due` allows immediate draws for urgent changes (`mark_dirty`), and coalesces
   time-only changes (`time_pos`/`duration`, `mark_time_dirty`) to one render per
   `TIME_RENDER_INTERVAL_NS` = 125 ms (~8 Hz). Failed sends stay dirty for retry.
5. Wait via `mpv.Player.wait(p, timeout)` where `wait_timeout` returns 33 ms while a fade
   animation is in flight; otherwise 250 ms capped by the next auto-hide deadline, pending
   throttled time render or config poll deadline (mpv events wake the wait immediately).
6. Handle the event, then drain up to 256 additional events via `poll()` (bounded per iteration).
   - `.Text`: handle state mapping (and `media-title` -> window title); process a pending media
     path; track-list changes sync secondary subtitles; flush pinch.
   - `.Number`: state mapping (`time_pos`/`duration` time-dirty, others urgent); enforce loop;
     flush pinch.
   - `.Unset`: state/intercept mapping (media-title -> window title; track-list -> sync
     secondary; touch/path/sub fields reset appropriately); flush pinch.
   - `.Loaded`: mark `loaded_any`, clear idle, read `path` and process new path (or close study on
     same-path reload), sync secondary, maybe prompt resume; touch and mark dirty unless the first
     load must stay startup-hidden. A `mouse-pos` update wakes hidden controls on movement; the
     initial property snapshot and window-map enter do not wake a startup-hidden session until
     the pointer moves while already over the window or hovers a control.
   - `.Seeked`: touch activity, mark dirty. `.PlaybackRestart`: no-op.
   - `.Ended(Failed(msg))`: save resume forced, set `last_error`/pill `Playback error: <msg>`;
     continue with the next playlist entry if one exists (`has_playlist_entry`), else end with
     `Outcome.Failed(msg)`.
   - `.Ended(Finished)`: save resume forced, clear the finished media's resume entry, set idle
     when no next entry remains.
   - Other end reasons (Stopped/Quit/etc.): save resume forced.
   - `.Message`: input handling (can request quit). `.Shutdown`: return `Outcome.Ok`.
7. On loop exit (quit/failure), force one final resume save and sync the overlay once.
   `Outcome` is `Ok` or `Failed(str)` with `exit_code()` (0/1) and `message()`.

Non-fatal command/playback/config errors are kept in `Session.last_error` and the error pill;
`main` prints `Outcome.message()` or, if `Outcome.Ok` and `last_error != ""`, the last error to
stderr on exit. The error pill is rendered verbatim (escaped/truncated) and is not a hit target.

## MPRIS integration (v0.1 contract)

`src/mpris.blood` implements MPRIS 2.2 and ScreenSaver inhibit in pure Blood with no new FFI
symbols. The runtime integration (landing with the v0.1 release) wires it into the loop as
follows (see [`MPRIS.md`](MPRIS.md) for the full object model):

- `Mpris.connect()` at startup (optional): connection failure disables MPRIS silently and never
  affects playback.
- The session-bus socket is included in the event loop (poll alongside mpv events) and
  `Mpris.poll(0)`/`poll(timeout_ms)` returns `MprisCommand` values which are mapped to the same
  player/controller actions (play/pause/stop, next/prev, seek/set position, volume/rate,
  fullscreen, loop/shuffle, `OpenUri`, `Raise`, `Quit`).
- Player state is pushed back with `Mpris.set_state` (metadata from track list/media title,
  status from paused/idle/loading, position, volume, rate, fullscreen, capabilities, loop/shuffle)
  so `PropertiesChanged` signals are emitted for changed properties; `Position` is not signalled.
- While playing, `Mpris.inhibit(true)` requests a ScreenSaver inhibit and `inhibit(false)`
  releases it on pause/stop/exit (best effort).
- The connection is closed on exit; no bus is required for any other feature.

## `src/main.blood`

Order of operations:

1. `std.os.args_bytes()` → `Cli.parse_bytes` so non-UTF-8 positional paths survive as raw bytes.
   Parse errors print `CliError.report()` to stderr and exit **2** (no libmpv initialization).
2. `--help` / `--version` print `Cli.help_text()` / `Cli.version_text()` and exit **0** before
   opening libmpv or reading config.
3. Unless `cli.no_config`, resolve the config directory with
   `Config.dir_from_os(cli.config_dir, $XDG_CONFIG_HOME, $HOME/$USERPROFILE, $APPDATA, std.os.target())`
   (Linux XDG or `~/.config/blood-mp`, macOS `~/Library/Application Support/blood-mp`, Windows
   `%APPDATA%\blood-mp`):
   - `config.conf` (if present): read and `Config.parse`; read/parse errors are printed to stderr
     with the path and exit **2**. Config reads are bounded (oversized files rejected).
   - `mpv.conf` (if present): read, parsed and validated by blood-mp itself. Unsafe options
     (CLI denylist plus `tls-verify`, including list-action suffixes/aliases) cause the file to
     be ignored with a stderr warning; profiles/sections ignored. Valid options are applied
     between player defaults and CLI pass-through options (CLI wins).
   - an existing `input.conf` is reported as ignored on stderr.
4. Build options with `player.build_options(mpv_conf_opts, cli.option_pairs())` (Wayland/X11 app
   options are emitted on Linux only).
5. Inside `provide { mpv.Lib, std.Unsafe }`: open the player via `player.open_raw(options,
   cli.inputs_raw)` (failure prints the libmpv error and exits **1**); mpv starts loading media
   inside `open_raw`. While that runs, compute the resume path from
   `XDG_STATE_HOME`/`HOME`/`LOCALAPPDATA` (independent of `--no-config`), build the theme with
   `theme_from_config(cfg)` (non-Linux targets default to platform fonts unless `ui-font` is
   set), create `Session.new(theme, now)`, call `Session.configure(cfg, config_text, config_path,
   resume_path, home)`, apply `sub-*`/`osd-*` config properties with `apply_config_props`,
   seed `last_config_check_ns`, run `player.run(p, mut session)`, print
   `Outcome.message()` (or `last_error` on success) to stderr, and return
   `Outcome.exit_code(outcome)` (`0`/`1`).

Exit codes: `0` normal/help/version, `1` libmpv open failure or playback/load failure, `2` CLI or
startup config error. There are no separate 3/4 codes.

## Tests

**301 tests** live in `src/*_tests.blood`; run `blood test` (or `nix develop -- blood test`). ASan/UBSan runs pass locally on Linux; CI also runs macOS and Windows. Key
suites:

- `src/input_tests.blood`: section bodies/command helpers, text section keys, key-binding
  message decoding (5/6/7-arg shapes, press/release/repeat/canceled/bad scale/non-binding),
  mouse-pos/osd-dimensions/playlist JSON parsing.
- `src/overlay_tests.blood`: pure plan transitions, PlayResY calculation, headless overlay
  send/skip/clear/error with libmpv (`vo=null ao=null`).
- `src/player_tests.blood`: option ordering/defaults, action→command mapping, number formatting,
  property mapping (including title-marquee phase reset), session helpers, title marquee ticks/wait timeout, mpv.conf validation and precedence, CLI alias/list
  accumulation, settings/persistence/live reload, track list/dual subtitles, study sidecar/live
  capture/search/loop, prompt/folder/M3U loading, resume store, window title, raw input, text
  section, and headless integration tests (generated `av://lavfi` media, observed state, clean
  loop exit, missing-file failure, playlist failure continuation, auto-hide/visibility, error
  pill, idle player with synthetic input).
- `src/controller_tests.blood`, `src/look_tests.blood`, `src/ass_tests.blood`,
  `src/themes_tests.blood`: controller state/layout/hit-test/actions/drawing including all panels,
  idle/resume/audio cards, text input, hierarchical settings root/sub-pages/sliders/choices,
  title-slot layout and seamless marquee phases/clipping, settings inline edit validation/
  routing, UI-scale confirmation/Keep/Revert/timeout, tracks/study/playlist navigation, themes and
  theme presets, ASS builders, edge cases and degenerate inputs.
- `src/cli_tests.blood`, `src/config_tests.blood`, `src/main_tests.blood`: CLI parsing/denylist/
  help/version and raw bytes, config parsing/getters/save/paths, theme/config mapping,
  `resume_path_from`, persistence helpers.
- `src/library_tests.blood`: URLs/file URLs, `~` expansion, natural sort, directory scanning,
  M3U parse/serialize/save/load, resume serialization/upsert/load/save, recent files.
- `src/subtitles_tests.blood`: SRT/VTT/ASS/SSA parsing, text cleanup, timestamps, sidecar
  discovery priority, search semantics, replay lead-in, caps.
- `src/mpris_tests.blood`: D-Bus wire encoding/decoding, property/method dispatch, `PlayerState`,
  `PropertiesChanged`, address parsing, private `dbus-daemon` integration.
- `src/mpv_tests.blood`: FFI/lifecycle/observations/commands/overlay on headless libmpv.

## Known gaps / next steps

- **Playlist editing:** loading M3U via the open prompt and `library.save_playlist` exist, but
  there is no add/remove/reorder/save UI, recent-files UI, or file-browser panel; playlist panel
  selection is capped (default 8 visible rows, hard cap 64).
- **Study:** embedded subtitle search is live-capture only (no container subtitle extraction);
  sidecar search requires a local directory sidecar; no OCR, fuzzy search, or clip export.
- **Menus/modes:** no chapters menu, no speed menu, no global A-B loop or loop/shuffle UI, no
  audio/subtitle delay or sync menu beyond the subtitle delay/rows documented; dual-subtitle
  secondary track is auto-picked (no explicit secondary picker).
- **Config:** `mpv.conf` is not live-reloaded; only `config.conf` polls; `ui-accent` and
  `ui-font` are file-only (no settings row). With `--no-config`, settings apply in-session but
  are not persisted.
- **MPRIS:** requires a session bus using a path socket (`unix:abstract=...` unsupported by Blood
  0.0.26 std); `HasTrackList=false`; runtime wiring is implemented for v0.1.
- **Input:** `input.conf` is never loaded; forced sections override mpv default bindings for the
  keys we bind (other mpv defaults stay active). Touchpad pinch gestures are not exposed by mpv;
  touchscreen pinch uses `touch-pos` and touchpads zoom with two-finger scroll over the video or
  Ctrl+wheel. Drag-and-drop is mpv's built-in handler (`drag-and-drop=auto`); no
  custom drop overlay, and Wayland modifier behavior for Shift+drop is not guaranteed.
- **Rendering:** `State.draw()` generates the full ASS payload on dirty renders (overlay sends
  are change-gated, time updates throttled to ~8 Hz); there is no cached/incremental ASS
  single-buffer optimization. Fades tick at 33 ms; `ui-fade=0` snaps. Text widths are estimated
  rather than measured via `compute_bounds`.
- **Platforms:** Linux x86_64 (Nix also declares aarch64), macOS 15+ arm64 with Homebrew mpv,
  and Windows 10+ x86_64 with bundled `libmpv-2.dll`. MPRIS/D-Bus and ScreenSaver inhibit are
  Linux-only; macOS/Windows use mpv's native window. No custom window/renderer or TUI.
- `blood test` native pure/FFI tests need libmpv discoverable by the native test loader: Linux
  `libmpv.so.2` (enter `nix develop` so `BLOOD_CC` adds an RPATH on NixOS), macOS Homebrew
  `/opt/homebrew/lib` (rpath), Windows `libmpv-2.dll` (cacheable test children use a scrubbed
  system `PATH`, so CI copies it to `%SystemRoot%\System32`) — see `SETUP.md`.
