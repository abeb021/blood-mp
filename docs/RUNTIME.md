# Runtime: player, overlay, input and main wiring

This is the integration layer that turns the pure controller into a running
libmpv media player:

```
src/main.blood       CLI parse, config load, theme mapping, exit codes, provide { mpv.Lib, std.Unsafe }
src/cli.blood        pure CLI parsing, help/version, denied-option policy
src/config.blood     pure config.conf parsing/getters, comments-preserving save, paths
src/player.blood     options, open/load, property mapping, action -> command, event loop
src/overlay.blood    changed-only osd-overlay synchronization
src/input.blood      input sections, key-binding message decoding, JSON property parsers
src/mpv.blood        own direct libmpv FFI (only module with raw FFI)
src/controller.blood pure UI state/layout/hit-test/ASS
```

Only `src/mpv.blood` touches raw pointers/FFI. Everything above it uses owned
Blood values, typed events and the `mpv.Player` wrapper (which stays linear and
is closed by `main` with `defer mpv.Player.close(move p)`).

## `src/input.blood`

Pure builders and decoders:

- Sections: `MOUSE_SECTION` (`blood-mp-mouse`) holds mouse bindings;
  `KEYS_SECTION` (`blood-mp-keys`) holds keyboard bindings. Every line uses
  `script-binding <client-name>/<binding>` (the client name comes from
  `mpv.Player.client_name`, observed as `main` on mpv 0.42).
- Bindings:
  - `press`: `MBTN_LEFT`; mpv reports the press and release through the same
    `press` binding with state `dm-`/`um-`/`pm-` (and `uc`/`uc`-style canceled
    states). A click that starts over empty video toggles pause on release.
  - `zoom`: `MBTN_LEFT_DBL` (toggle fullscreen).
  - `up`/`down`: `WHEEL_UP`/`WHEEL_DOWN` (volume over the bar/mute/volume
    region).
  - `zoom_in`/`zoom_out`: `Ctrl+WHEEL_UP`/`Ctrl+WHEEL_DOWN` (picture zoom).
  - `close`: `ESC` and `MBTN_RIGHT`.
  - `key`: `SPACE`/`k`/`K`, `LEFT`/`RIGHT`, `HOME`/`END`, `UP`/`DOWN`, `m`/`M`,
    `f`/`F`/`F11`, `q`/`Q`, `n`/`N`/`p`/`P`/`>`/`<`, `l`/`L` (playlist panel),
    `[`/`]` (speed), `+`/`=`/`KP_ADD` and `-`/`_`/`KP_SUBTRACT` (zoom), `z`/`Z`
    (zoom reset), `v`/`V` (subtitles), `j`/`J` (next subtitle), `a`/`A` (next
    audio).
  - `menu`: `TAB` (playlist panel).
- Section builders: `press_body`, `zoom_body`, `wheel_body`, `zoom_wheel_body`,
  `close_body`, `key_body`, `menu_body`, `mouse_body`, `keys_body`. Command helpers:
  `define_section_command` (with `force`), `enable_section_command`,
  `disable_section_command` (all return `Vec<str>` for `Player.command`).
- `decode_message(args)` decodes mpv's `["key-binding", name, state, key,
  text, scale?, arg?]` client messages into `KeyEvent { name, phase, state,
  key, text, scale, mouse, canceled }` with helpers `pressed()`,
  `released()`, `repeated()`. `KeyPhase` is `Down`/`Up`/`Repeat`/`Press`/
  `Unknown`. It handles the 5-argument form sent by libmpv 0.37–0.39 (scale
  defaults to `1.0`), 6-argument synthetic/legacy messages and the 7-argument
  form from 0.40+ (with scale and optional arg); non-`key-binding` and short
  messages return `None`.
- JSON parsers (via `std.json.Cursor`, zero-copy over `std.bytes.of_str`):
  - `parse_mouse_pos`: `{"x":..,"y":..,"hover":bool}` (also accepts the
    `hovered` spelling). Missing fields default to `hovered=false, x=y=-1`.
  - `parse_osd_dimensions`: `{"w":..,"h":..,...}`.
  - `parse_playlist`: array of objects; row label is `title` when non-empty,
    otherwise `filename`; malformed/non-array gives `None`. Playlist metadata
    parsing/storage is bounded (entry count and label sizes are capped).

## `src/overlay.blood`

`Overlay` tracks `shown`, `last_ass` and `last_res_y`. `Overlay.plan` is pure
(`Skip`/`Send`/`Clear`): empty ASS clears only once if something was shown;
identical ASS at the same PlayResY is skipped; a hidden controller clears the
overlay with `format: none`. `Overlay.apply` calls
`mpv.Player.overlay` and only updates remembered state on success; failures
return `OverlayStatus.Failed(code)` and leave the previous state so the next
tick can retry. `Overlay.sync(p, state)` computes `state.draw()` and
`res_y_for(state)` (rounded `state.h` clamped to 100000, 0 when unusable).

## `src/player.blood`

### Options

Option application order is:

1. `mpv.Player.open` safe defaults: `config=no`, `load-scripts=no`, `ytdl=no`,
   `tls-verify=yes`.
2. Built-in player defaults: `vo=gpu-next`, `hwdec=auto-safe`, `osc=no`,
   `osd-bar=no`, `osd-on-seek=no`, `idle=once`, `force-window=yes` (always,
   including audio-only files and no-input idle), `wayland-app-id=blood-mp`,
   `x11-name=blood-mp`, `terminal=no`, `input-terminal=no`,
   `input-default-bindings=yes`, `input-vo-keyboard=yes`, `drag-and-drop=auto`,
   `auto-window-resize=no`, `keepaspect-window=no`, `title=blood-mp`.
   (`input-builtin-drag-and-drop` is not passed: it only exists in mpv 0.42,
   where it defaults to yes, and the built-in handler is always on in 0.37–0.41.)
3. Validated `mpv.conf` options, if present: blood-mp parses and validates the
   file itself (profiles/sections are ignored; unsafe options such as scripts,
   ytdl, config/input loading, IPC/log files and `tls-verify` weakenings cause
   the file to be ignored with a warning). `input.conf` is **not** loaded.
4. CLI pass-through options in command-line order, including working aliases
   `--sub-file`, `--audio-file`, `--external-file`, `--cover-art-file` and
   `--glsl-shader` (translated to list options; repeated occurrences
   accumulate).

Later options win, so CLI options override both `mpv.conf` and the built-in
defaults (for example `--vo=null --ao=null` stays effective in headless runs
even with an `mpv.conf`). Because `config=no` is applied, libmpv never reads
config/input files behind our back.

### Opening and loading

`open(options, inputs)` opens the handle, installs and enables both input
sections, observes the property table, and issues `loadfile <input> replace`
for the first input and `loadfile <input> append` for the rest. No inputs
leaves mpv idle with `force-window=yes`; with `idle=once` it waits for a file
and exits after playback of a loaded playlist finishes. Audio-only files also
get a window because `force-window=yes` is always set. Setup/command failures
close the handle and return `PlayerError { code, text }`.

Observed properties (`OBSERVED` const, token constants `TOK_*`):

| Token | Property | Format | Controller field |
| --- | --- | --- | --- |
| 1 | `time-pos` | double | `time_pos` |
| 2 | `duration` | double | `duration` |
| 3 | `pause` | string (`yes`/`no`) | `paused` |
| 4 | `mute` | string | `muted` |
| 5 | `volume` | double | `volume` |
| 6 | `media-title` | string | `title` |
| 7 | `mouse-pos` | string JSON | `x`, `y`, `hovered` (`leave()` when not hovered) |
| 8 | `osd-dimensions` | string JSON | `w`, `h` |
| 9 | `fullscreen` | string | `fullscreen` |
| 10 | `paused-for-cache` | string | `buffering` (also clears percent when off) |
| 11 | `cache-buffering-state` | double | `buffering_percent` (0..100) |
| 12 | `playlist-count` | double | `playlist_count` |
| 13 | `playlist-pos` | double | `playlist_index` (`-1` clamps to 0) |
| 14 | `playlist` | string JSON | `playlist` row labels |
| 15 | `speed` | double | `speed` |
| 16 | `sub-visibility` | string | `Session.sub_visible` (tracked, not drawn yet) |
| 17 | `video-zoom` | double | `zoom` (clamped -10..10) |
| 18 | `touch-pos/count` | double | `Session.touch_count` (2+ cancels a touch click) |
| 19–22 | `touch-pos/0/x`, `0/y`, `1/x`, `1/y` | double | pinch distance → `pending_zoom` |

Metadata observed from media/playlist is bounded: `media-title` is capped at
2048 bytes, playlist rows at 2000 entries with labels capped at 1024 bytes
(UTF-8-safe truncation). Pure mapping
helpers `apply_text`, `apply_number`, `apply_unset` mutate a
`controller.State` and return whether anything changed.

### Touch and zoom

Two touch points (`touch-pos/count >= 2` with both points' x/y known) are
tracked as a pinch: the distance between the fingers is compared on every
update, `log2(new_dist / old_dist)` is clamped to ±0.5 per sample and queued in
`Session.pending_zoom`; the event loop flushes it as `Action.ZoomBy` (`add
video-zoom`) after each property event. `pinch_zoom_delta` is the pure helper.
A second finger also calls `controller.cancel_press` so the touch-emulated
left click cannot toggle pause during a pinch. `video-zoom` observations keep
`State.zoom` in sync and the controller shows a percentage badge when zoom is
not 100%. Touchpad pinch is not exposed by mpv; Ctrl+wheel/two-finger scroll
drives zoom on touchpads.

### Actions → mpv commands

`command_for(action)` is pure; `Session.execute` applies the optimistic
`State.apply(action)` and runs the command:

| Controller action | Command |
| --- | --- |
| `TogglePause` | `cycle pause` |
| `SeekTo(t)` | `seek <t> absolute+exact` (clamped to ≥ 0) |
| `SeekBy(d)` | `seek <d> relative+exact` |
| `SetVolume(v)` | `set volume <v>` (clamped 0..100) |
| `VolumeBy(d)` | `add volume <d>` |
| `ToggleMute` | `cycle mute` |
| `ToggleFullscreen` | `cycle fullscreen` |
| `Next` / `Previous` | `playlist-next` / `playlist-prev` |
| `PlaylistPlay(i)` | `playlist-play-index <i>` |
| `SpeedBy(d)` | `add speed <d>` |
| `ToggleSubtitles` / `NextSubtitle` / `NextAudio` | `cycle sub-visibility` / `cycle sub` / `cycle audio` |
| `ZoomBy(d)` / `ZoomReset` | `add video-zoom <d>` / `set video-zoom 0` |
| `Quit` | `quit` |
| `OpenMenu` / `CloseMenu` / `None` | UI only (`State.apply`), no command |

Non-finite seek/volume values produce no command. Numbers are formatted with
`format_number` (fixed 3 decimals, trailing zeros trimmed; `0` for `-0` and
non-finite). Failed commands set `Session.last_error` and the in-window
`State.error` pill instead of failing silently.

### Input bindings in the loop

`Session.handle_message` decodes `key-binding` messages (5/6/7-argument shapes,
see `input.blood`):

- `press`: on `pressed()` refreshes the pointer and calls `controller.press`;
  on `released()` calls `controller.release` (emitting `SeekTo`/`SetVolume` for
  drags and `TogglePause` for a click that started on empty video); on
  canceled states cancels the drag/click.
- `zoom`: pressed toggles fullscreen.
- `up`/`down`: pressed/repeated calls `controller.wheel` with ±`scale`
  (default 1); acts only when the pointer is over the bar/mute/volume area.
- `zoom_in`/`zoom_out`: pressed/repeated emits `ZoomBy(±0.1 * scale)`.
- `close`: pressed closes an open menu (`controller.key_action("ESC")`);
  otherwise hides the controller explicitly. A hide does not count as activity,
  so the next loop tick does not immediately fade the controls back in.
- `menu`: pressed maps to `controller.key_action("TAB")` (toggle menu).
- `key`: pressed/repeated maps `ev.key` through `controller.key_action`
  (`SPACE`/`k` pause, left/right seek, up/down volume, `Home`/`End` jump,
  `m` mute, `f`/`F11` fullscreen, `q` quit, `n`/`p`/`<`/`>` previous/next,
  `l` playlist panel, `[`/`]` speed, `v` subtitles, `j` next subtitle,
  `a` next audio, zoom keys; `TAB` and `ESC` are handled by the dedicated
  bindings above).
- Mouse movement (`mouse-pos` updates) counts as activity and wakes hidden
  controls; a click/wheel while hidden is applied rather than swallowed.
  Drag-and-drop is handled by mpv's built-in handler (`drag-and-drop=auto`):
  dropped files replace the playlist and the observed playlist properties update
  the panel.

All input bindings touch activity so the controller fades in.

### Event loop and auto-hide

`run(p, mut session)` drives the loop using `std.sys.Clock.now()` for
monotonic time:

1. Compute `dt` and auto-hide `want_visible` (active while menu open, a drag
   is held, pointer is over a control, paused, buffering, or an error pill is
   shown; otherwise visible for `theme.hide_delay` seconds after the last
   activity), then advance the fade via `Session.advance(dt, want_visible)`.
   When `ui-fade` is 0 (`theme.fade_seconds == 0`), `advance` snaps immediately
   instead of fading.
2. Overlay rendering is dirty-gated (`Session.render_dirty`/`render_urgent`):
   `State.draw()` and `overlay.sync()` run only when a field that affects
   drawing changed (or the fade/visibility changed); hidden states whose
   overlay is already cleared skip drawing entirely. Actions, key/button
   input, errors and `Loaded`/`Seeked` mark the render urgent and draw
   immediately. Time-only progress updates (`time_pos`/`duration`) are
   coalesced to at most one render per `TIME_RENDER_INTERVAL_NS` (125 ms,
   ~8 Hz); `Seeked` and user actions bypass the throttle. Pointer motion over
   empty video updates `x`/`y` without forcing a redraw unless hover target,
   tooltip/preview or a drag changes. Within `Overlay.apply`, the mpv
   `osd-overlay` command is still issued only when the ASS/PlayResY changes.
3. `mpv.Player.wait(timeout)` uses 33 ms only while a fade animation is in
   flight; otherwise the wait cap is 250 ms, shortened to the next auto-hide
   deadline or pending throttled time render when sooner (mpv events still
   wake the wait immediately). Then drain up to 256 `poll()` events.
4. Events: observed property updates map into state (and mark dirty only when
   the observed value actually changed); `Loaded` sets `loaded_any`, touches
   activity and marks urgent; `Seeked` touches activity (shows the controller)
   and marks urgent; `Message` decodes input as above; `Ended(Failed(msg))`
   records the failure (stderr/error pill) and skips to the next playlist entry
   when one remains; if no valid entry can be played the run ends with
   `Outcome.Failed(msg)`; `Shutdown` ends the loop (normal end-of-playlist with
   `idle=once`, or user quit). A `Quit` action sends `quit` and exits with
   `Outcome.Ok`.
5. Command failures, playback failures and input errors update
   `Session.last_error` and `controller.State.error` (the in-window error pill)
   as well as stderr diagnostics for terminal launches. The final overlay sync
   runs before returning.

`Outcome` is `Ok` or `Failed(str)` with `exit_code()` (0/1) and `message()`.

## `src/main.blood`

Order of operations:

1. `std.os.args()` → `Cli.parse`. Parse errors print `CliError.report()` to
   stderr and exit **2** (no libmpv initialization).
2. `--help` / `--version` print `Cli.help_text()` / `Cli.version_text()` and
   exit **0** before opening libmpv or reading config.
3. Without `--no-config`, resolve the directory with `Config.dir_from(cli.config_dir,
   $XDG_CONFIG_HOME, $HOME)`:
   - `config.conf` (if present): read and `Config.parse`; read/parse errors are
     printed to stderr and exit **2**. Config reads are bounded (oversized files
     are rejected).
   - `mpv.conf` (if present): read, parsed and validated by blood-mp itself.
     Unsafe options (the CLI denylist plus `tls-verify`, including list-action
     suffixes/aliases) cause the file to be ignored with a stderr warning;
     profiles/sections are ignored. Valid options are applied between player
     defaults and CLI pass-through options (CLI wins).
   - `input.conf` is not loaded.
4. `theme_from_config(cfg)` maps `ui-scale`, `ui-accent` (6 or 8 hex digits,
   RGB used), `ui-hide-delay`, `ui-fade` (seconds; `0` disables fading) and
   `ui-font` onto `look.Theme`; unknown keys and invalid values are ignored
   (other `ui-*` / subtitle / OSD keys are stored but not applied yet).
5. Build options via `player` (built-in defaults → validated `mpv.conf` → CLI
   pass-through) and run inside `provide { mpv.Lib, std.Unsafe }`: open the
   player, create `Session.new(theme, now)`, run the loop, print
   `Outcome.message()` to stderr on failure (command/playback errors also set
   the in-window error pill), close the handle.

Exit codes: `0` normal/help/version, `1` libmpv open failure or
playback/load failure, `2` CLI or config error. There are no separate 3/4
codes.

## Tests

139 tests live in `src/*_tests.blood`; run `blood test` (or `nix develop --
blood test`). Key suites:

- `src/input_tests.blood`: section bodies/command helpers, key-binding message
  decoding (5/6/7-arg shapes, press/release/repeat/canceled/bad scale/non-binding),
  mouse-pos/osd-dimensions/playlist JSON parsing.
- `src/overlay_tests.blood`: pure plan transitions, PlayResY calculation,
  headless overlay send/skip/clear/error with libmpv (`vo=null ao=null`).
- `src/player_tests.blood`: option ordering/defaults, action→command mapping,
  number formatting, property mapping, session helpers, mpv.conf validation and
  precedence, CLI alias/list accumulation, headless integration tests
  (generated `av://lavfi` media, observed state, clean loop exit, missing-file
  failure, playlist failure continuation, auto-hide/visibility, error pill,
  idle player with synthetic input).
- `src/controller_tests.blood`, `src/look_tests.blood`, `src/ass_tests.blood`:
  controller state/layout/hit-test/actions/drawing (including error pill and
  edge-case inputs), theme helpers, ASS builders.
- `src/cli_tests.blood`, `src/config_tests.blood`, `src/main_tests.blood`:
  CLI parsing/denylist/help/version, config parsing/getters/save/paths,
  `theme_from_config` mapping and fallbacks (`ui-fade=0` included).
- `src/mpv_tests.blood`: FFI/lifecycle/observations/overlay on headless libmpv.

## Known gaps / next steps

- No menus for audio/subtitle track selection, chapters, speed or settings yet;
  `sub-visibility` is observed into `Session.sub_visible` but not drawn. Hotkeys
  cover subtitles/audio cycling (`v`/`j`/`a`), speed (`[`/`]`), zoom and the
  playlist panel.
- Playlist panel rows are click-only; there is no independent panel scroll or
  keyboard row navigation, and the panel caps at 8 rows. Tracks/chapters menus
  remain future work.
- `input.conf` is not loaded; keys in the enabled `force` sections override
  mpv's default bindings for the keys we bind (other mpv defaults such as `s`
  screenshot, `0`/`9`, speed/seek defaults remain active). `mpv.conf`
  profiles/sections are ignored.
- `config.conf` applies only the documented five `ui-*` keys; subtitle/OSD keys
  are stored but ignored, and there is no settings UI/persistence or live
  reload yet.
- `State.draw()` runs every loop tick (overlay sends are change-gated, but ASS
  generation is not cached); fade animations depend on the 33 ms tick while
  visible unless `ui-fade=0` snaps.
- `blood test` native pure/FFI tests need `libmpv.so.2` discoverable by the
  native test loader; on NixOS without a system loader path run inside
  `nix develop` (the `BLOOD_CC` wrapper adds an RPATH) — see `SETUP.md`.
