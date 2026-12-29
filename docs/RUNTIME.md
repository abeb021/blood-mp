# Runtime: player, overlay, input and main wiring

This is the integration layer that turns the pure controller into a running
libmpv media player:

```
src/main.blood       CLI parse, config load, theme mapping, exit codes, provide { mpv.Lib, std.Unsafe }
src/player.blood     options, open/load, property mapping, action -> command, event loop
src/overlay.blood    changed-only osd-overlay synchronization
src/input.blood      input sections, key-binding message decoding, JSON property parsers
src/mpv.blood        own direct libmpv FFI (unchanged, only module with raw FFI)
src/controller.blood pure UI state/layout/hit-test/ASS (unchanged)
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
    `press` binding with state `dm-`/`um-`/`pm-` (and `uc` for a canceled drag).
    A click that starts over empty video toggles pause on release.
  - `zoom`: `MBTN_LEFT_DBL` (toggle fullscreen).
  - `up`/`down`: `WHEEL_UP`/`WHEEL_DOWN` (volume over the bar).
  - `zoom_in`/`zoom_out`: `Ctrl+WHEEL_UP`/`Ctrl+WHEEL_DOWN` (picture zoom).
  - `close`: `ESC` and `MBTN_RIGHT`.
  - `key`: `SPACE`/`k`, `LEFT`/`RIGHT`, `HOME`/`END`, `UP`/`DOWN`, `m`, `f`/`F11`,
    `q`, `n`/`p`/`>`/`<`, `l` (playlist panel), `[`/`]` (speed), `+`/`=`/`KP_ADD`
    and `-`/`_`/`KP_SUBTRACT` (zoom), `z` (zoom reset), `v` (subtitles),
    `j` (next subtitle), `a` (next audio).
  - `menu`: `TAB` (playlist panel).
- Section builders: `press_body`, `zoom_body`, `wheel_body`, `zoom_wheel_body`,
  `close_body`, `key_body`, `menu_body`, `mouse_body`, `keys_body`. Command helpers:
  `define_section_command` (with `force`), `enable_section_command`,
  `disable_section_command` (all return `Vec<str>` for `Player.command`).
- `decode_message(args)` decodes mpv's `["key-binding", name, state, key,
  text, scale, arg?]` client messages into `KeyEvent { name, phase, state,
  key, text, scale, mouse, canceled }` with helpers `pressed()`,
  `released()`, `repeated()`. `KeyPhase` is `Down`/`Up`/`Repeat`/`Press`/
  `Unknown`. Non-`key-binding` and short messages return `None`.
- JSON parsers (via `std.json.Cursor`, zero-copy over `std.bytes.of_str`):
  - `parse_mouse_pos`: `{"x":..,"y":..,"hover":bool}` (also accepts the
    `hovered` spelling). Missing fields default to `hovered=false, x=y=-1`.
  - `parse_osd_dimensions`: `{"w":..,"h":..,...}`.
  - `parse_playlist`: array of objects; row label is `title` when non-empty,
    otherwise `filename`; malformed/non-array gives `None`.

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

`build_options(has_inputs, passthrough, mpv_conf_dir)` emits, in order:

`vo=gpu-next`, `hwdec=auto-safe`, `osc=no`, `osd-bar=no`, `osd-on-seek=no`,
`idle=once`, `force-window=yes` (only when there are no inputs),
`wayland-app-id=blood-mp`, `x11-name=blood-mp`, `terminal=no`,
`input-terminal=no`, `input-default-bindings=yes`, `input-vo-keyboard=yes`,
`drag-and-drop=auto`, `input-builtin-drag-and-drop=yes`,
`auto-window-resize=no`, `keepaspect-window=no`, `title=blood-mp`; then
optional `config=yes`/`config-dir=<dir>`; then every CLI pass-through option
in command-line order.

`mpv.Player.open` prepends its safe defaults (`config=no`, `load-scripts=no`,
`ytdl=no`, `tls-verify=yes`) before these. CLI options (for example
`--vo=null --ao=null`) therefore override the player defaults, including in
headless tests.

### Opening and loading

`open(options, inputs)` opens the handle, defines and enables both input
sections, observes the property table, and issues `loadfile <input> replace`
for the first input and `loadfile <input> append` for the rest. No inputs
leaves mpv idle with `force-window=yes`; with `idle=once` it waits for a file
and exits after playback of a loaded playlist finishes. Setup/command
failures close the handle and return `PlayerError { code, text }`.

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

Pure mapping helpers `apply_text`, `apply_number`, `apply_unset` mutate a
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
not 100%.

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
non-finite).

### Input bindings in the loop

`Session.handle_message` decodes `key-binding` messages:

- `press`: on `pressed()` calls `controller.press` with the stored pointer; on
  `released()` calls `controller.release` (emitting `SeekTo`/`SetVolume` for
  drags and `TogglePause` for a click that started on empty video); on canceled
  states cancels the drag/click.
- `zoom`: pressed toggles fullscreen.
- `up`/`down`: pressed/repeated calls `controller.wheel` with ±`scale`
  (default 1); acts only when the pointer is over the bar/mute/volume area.
- `zoom_in`/`zoom_out`: pressed/repeated emits `ZoomBy(±0.1 * scale)`.
- `close`: pressed closes an open menu (`controller.key_action("ESC")`);
  otherwise hides the controller.
- `menu`: pressed maps to `controller.key_action("TAB")` (toggle menu).
- `key`: pressed/repeated maps `ev.key` through `controller.key_action`
  (`SPACE`/`k` pause, left/right seek, up/down volume, `Home`/`End` jump,
  `m` mute, `f`/`F11` fullscreen, `q` quit, `n`/`p`/`<`/`>` previous/next,
  `l` playlist panel, `[`/`]` speed, `v` subtitles, `j` next subtitle,
  `a` next audio; `TAB` and `ESC` are handled by the dedicated bindings above).
  Drag-and-drop is handled by mpv's built-in handler (`drag-and-drop=auto`):
  dropped files replace the playlist and the observed playlist properties update
  the panel.

All bindings update `last_activity_ns` so the controller fades in.

### Event loop and auto-hide

`run(p, mut session)` drives the loop using `std.sys.Clock.now()` for
monotonic time:

1. Compute `dt`, auto-hide `want_visible` (active while menu open, a drag is
   held, pointer is over a control, paused, or buffering; otherwise visible
   for `theme.hide_delay` seconds after the last activity), call
   `state.advance(dt, want_visible)` and `overlay.sync(p, state)`. The overlay
   command is only issued when the ASS/PlayResY changes.
2. `mpv.Player.wait(timeout)` with 33 ms while visible/fading and 250 ms while
   hidden, then drain up to 256 `poll()` events.
3. Events: observed property updates map into state; `Loaded` sets
   `loaded_any` and touches activity; `Seeked` touches activity (shows the
   controller); `Message` decodes input as above; `Ended(Failed(msg))` returns
   `Outcome.Failed(msg)` unless another playlist entry remains; `Shutdown`
   ends the loop (normal end-of-playlist with `idle=once`, or user quit).
   A `Quit` action sends `quit` and exits with `Outcome.Ok`.
4. The final overlay sync runs before returning.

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
     printed to stderr and exit **2**.
   - `mpv.conf` (if present): read and check with `player.mpv_config_problem`.
     Only a safe file enables `config=yes` + `config-dir=<dir>`. A file
     containing any unsafe key is ignored with a stderr warning; unsafe keys
     are the CLI denylist plus `tls-verify` (so it cannot silently weaken the
     safe defaults). `input.conf` in the same directory is then loaded by
     libmpv as part of `config=yes`; it is not parsed here.
4. `theme_from_config(cfg)` maps `ui-scale`, `ui-accent` (6 or 8 hex digits,
   RGB used), `ui-hide-delay`, `ui-fade` (seconds) and `ui-font` onto
   `look.Theme`; unknown keys and invalid values are ignored (the other
   documented `ui-*` / subtitle keys are future work).
5. Build options via `player.build_options` and run inside
   `provide { mpv.Lib, std.Unsafe }`: open the player, create
   `Session.new(theme, now)`, run the loop, print `Outcome.message()` to stderr
   on failure, close the handle.

Exit codes: `0` normal/help/version, `1` libmpv open failure or playback/load
failure, `2` CLI or config error.

## Tests

- `src/input_tests.blood`: section bodies/command helpers, key-binding message
  decoding (press/release/repeat/press-only/canceled/bad scale/non-binding),
  mouse-pos/osd-dimensions/playlist JSON parsing.
- `src/overlay_tests.blood`: pure plan transitions, PlayResY calculation,
  headless overlay send/skip/clear/error with libmpv (`vo=null ao=null`).
- `src/player_tests.blood`: default options and ordering, action→command
  mapping, number formatting, property mapping, session helpers, mpv.conf
  guard, and headless integration tests (generated `av://lavfi` media,
  observed state, clean loop exit, missing-file failure, idle player with
  synthetic `keypress q` through the input section).
- `src/main_tests.blood`: `theme_from_config` mapping and fallbacks.

## Known gaps / next steps

- No UI for audio/subtitle track selection, chapters, speed menu or settings
  menu yet; `sub-visibility` is observed into `Session.sub_visible` but not
  shown/edited. Only the playlist panel exists (menus v1).
- Keyboard keys in the enabled `force` sections are taken from mpv's clever
  default key handling; keys not listed (e.g. volume `9`/`0`, `v` subtitles,
  fullscreen key variants) still use mpv defaults. Remapping via `input.conf`
  is overridden for our bound keys by design.
- `mpv.conf` loading relies on libmpv `config=yes`; because libmpv reads the
  file during initialization, options there can take precedence over
  pre-init CLI defaults. The safety guard blocks script/ytdl/config/TLS
  breakage, but a future pass could parse `mpv.conf` and merge it explicitly
  after CLI ordering is decided. `input.conf` is loaded implicitly by mpv
  whenever `config=yes` is used.
- `config.conf` only maps the listed `ui-*` keys; subtitle/osd keys (`sub-*`,
  `osd-*`) are not applied to mpv yet (they are simply parsed and ignored).
- `force-window=yes` is only set for the no-input idle case; audio-only files
  with `vo=gpu-next` and `osc=no` may not open a window unless the user passes
  `--force-window=yes`. Revisit once audio-only UX is designed.
- `state.draw()` renders on every time-position change; there is no text
  measurement caching. Overlay send is change-gated, but ASS generation still
  runs each tick while the property updates. Fade animations depend on the
  33 ms tick while visible.
- `blood test` native pure tests need `libmpv.so.2` discoverable by the native
  test loader; on NixOS without a system loader path run with a `BLOOD_CC`
  wrapper that appends `-Wl,-rpath,/run/current-system/sw/lib` (CI/Ubuntu has
  the library in the default path).
- Exit code 3/4 from the earlier plan (libmpv init vs stopped early) are not
  distinguished: both map to 1 per the runtime slice contract.
