# libmpv binding API (`src/mpv.blood`)

Our own direct libmpv FFI layer: no external Blood packages, no C bridge, no C headers copied.
All raw pointers, `extern` declarations and C struct layouts live in `src/mpv.blood`; callers
use owned Blood values and typed events.

`package.blood` lists the exact 20 libmpv/libc symbols declared in `mpv.Lib` and links
`Link { libs: ["mpv"] }`. Built/tested against mpv **0.42.0** / libmpv client API **2.6.0**
locally and with the Nix build (mpv 0.42), and libmpv **0.37** in Linux CI (Ubuntu 24.04);
supported client API range is **2.x** (libmpv 0.37+). 0.42.0 is the newest version tested; newer
0.4x releases are expected to work via client API 2.x but are not verified here. The binding is
our own direct FFI layer and is wired into the full runtime (`player.blood`, `overlay.blood`,
`input.blood`, `main.blood`) — see [`RUNTIME.md`](RUNTIME.md).

**MPRIS does not change libmpv or this binding.** `src/mpris.blood` is a separate pure-Blood
D-Bus/MPRIS 2.2 module built on `std.sys.Unix`/`Net`/`Poll`; it adds no symbols to `mpv.Lib` or
`package.blood`'s FFI allowlist, no C bridge and no D-Bus/GIO dependency. The FFI surface stays
the 20 symbols below (see [`MPRIS.md`](MPRIS.md)).

Version matrix notes:

- `Player.open` works across the supported libmpv range; the client API version is reported by
  `api_version()`.
- `osd-overlay`/`osd-dimensions`/property observations are stable across 0.37–0.42.
- Input `key-binding` client messages have a 5-argument shape on libmpv 0.37–0.39 (no scale/arg;
  scale defaults to 1.0) and a 7-argument shape on 0.40+; `src/input.blood` decodes both (plus
  the 6-argument synthetic form), so input works on both sides of that change.
- `Player.command_bytes` passes one argument as raw bytes (used for non-UTF-8 Linux filenames via
  `loadfile`); NUL in any argument returns `ERROR_INVALID_PARAMETER`.

Properties observed by the runtime (28 tokens, `OBSERVED` in `src/player.blood`): the original
22 (`time-pos`, `duration`, `pause`, `mute`, `volume`, `media-title`, `mouse-pos`,
`osd-dimensions`, `fullscreen`, `paused-for-cache`, `cache-buffering-state`, `playlist-count`,
`playlist-pos`, `playlist`, `speed`, `sub-visibility`, `video-zoom`, `touch-pos/count`,
`touch-pos/0/x|y`, `touch-pos/1/x|y`) plus `track-list`, `path`, `sub-delay`, `sub-text`,
`sub-start` and `sub-end`. Tokens 23–28 tolerate observation failure on older/unavailable
properties; tokens 1–22 are mandatory. `track-list`/`playlist` JSON is parsed by runtime helpers
with bounded sizes (see [`RUNTIME.md`](RUNTIME.md#observed-properties)).

## Wiring

`mpv.Lib` is a `shareable extern service` and the raw-pointer functions need `std.Unsafe`.
Roots (`main` and tests) open both once and call the public API inside:

```blood
provide { mpv.Lib, std.Unsafe } {
    let p = match mpv.Player.open([("vo", "null"), ("ao", "null"), ("idle", "yes")]) {
        .Ok(p) => p
        .Err(err) => { /* err.code, err.text */ return 1 }
    }
    defer mpv.Player.close(move p)
    // ...
}
```

`Player` is a **linear** owning wrapper around `mpv_handle*`: it cannot be copied implicitly and
must be consumed exactly once with `Player.close(move p)`. `Player.open` cleans up the handle
itself on any option/init failure. Because `SAFE_DEFAULTS` includes `config=no`, libmpv does not
implicitly load `mpv.conf`/`input.conf`; the app parses/validates `mpv.conf` itself and never
loads `input.conf`.

## Constants

Formats (`enum mpv_format`):

| Constant | Value |
| --- | --- |
| `FORMAT_NONE` | 0 |
| `FORMAT_STRING` | 1 |
| `FORMAT_OSD_STRING` | 2 |
| `FORMAT_FLAG` | 3 |
| `FORMAT_INT64` | 4 |
| `FORMAT_DOUBLE` | 5 |
| `FORMAT_NODE` | 6 |
| `FORMAT_NODE_ARRAY` | 7 |
| `FORMAT_NODE_MAP` | 8 |
| `FORMAT_BYTE_ARRAY` | 9 |

Event ids (`enum mpv_event_id`), used internally by `Event` decoding:

| Constant | Value |
| --- | --- |
| `EVENT_NONE` | 0 |
| `EVENT_SHUTDOWN` | 1 |
| `EVENT_START_FILE` | 6 |
| `EVENT_END_FILE` | 7 |
| `EVENT_FILE_LOADED` | 8 |
| `EVENT_CLIENT_MESSAGE` | 16 |
| `EVENT_SEEK` | 20 |
| `EVENT_PLAYBACK_RESTART` | 21 |
| `EVENT_PROPERTY_CHANGE` | 22 |
| `EVENT_QUEUE_OVERFLOW` | 24 |
| `EVENT_HOOK` | 25 |

End-file reasons (`enum mpv_end_file_reason`): `END_EOF = 0`, `END_STOP = 2`, `END_QUIT = 3`,
`END_ERROR = 4`, `END_REDIRECT = 5`.

Error codes (`enum mpv_error`): `ERROR_SUCCESS = 0` down to `ERROR_GENERIC = -20` (all
`ERROR_*` values from `mpv/client.h` are exposed: `ERROR_EVENT_QUEUE_FULL`,
`ERROR_NOMEM`, `ERROR_UNINITIALIZED`, `ERROR_INVALID_PARAMETER`, `ERROR_OPTION_NOT_FOUND`,
`ERROR_OPTION_FORMAT`, `ERROR_OPTION_ERROR`, `ERROR_PROPERTY_NOT_FOUND`,
`ERROR_PROPERTY_FORMAT`, `ERROR_PROPERTY_UNAVAILABLE`, `ERROR_PROPERTY_ERROR`,
`ERROR_COMMAND`, `ERROR_LOADING_FAILED`, `ERROR_AO_INIT_FAILED`, `ERROR_VO_INIT_FAILED`,
`ERROR_NOTHING_TO_PLAY`, `ERROR_UNKNOWN_FORMAT`, `ERROR_UNSUPPORTED`,
`ERROR_NOT_IMPLEMENTED`, `ERROR_GENERIC`). Text for any code (including unknown codes) comes
from `mpv_error_string` via `error_text(code)`.

`SAFE_DEFAULTS` is the public 4-entry array applied by `Player.open` before caller options, in
this order:

1. `config=no`
2. `load-scripts=no`
3. `ytdl=no`
4. `tls-verify=yes`

## Types

- `Player` — linear owning handle. Methods below.
- `PlayerError { code: i32, text: str }` — returned by `Player.open`.
- `Bounds { x0, y0, x1, y1: f64 }` with `.width()`, `.height()` — ASS PlayRes bounds from
  `measure`.
- `EndReason`: `Finished` (EOF), `Stopped` (STOP), `Quit` (QUIT), `Failed(str)` (ERROR, with
  `mpv_error_string` text), `Redirect` (REDIRECT), `Unknown(i32)` (future reason value).
- `Event`: `None`, `Shutdown`, `Loaded`, `Ended(EndReason)`, `Message(Vec<str>)`,
  `Number(u64, f64)`, `Text(u64, str)`, `Unset(u64)`, `Seeked`, `PlaybackRestart`,
  `Hook(u64, u64)`, `Overflow`, `Other`. All strings/vectors are owned copies taken before the
  next `wait`/`poll`.

## API

| Function | Behavior |
| --- | --- |
| `api_version() -> (u32, u32)` | libmpv client API `(major, minor)`; returns `(2, 6)` on mpv 0.42 and a 2.x pair on supported 0.37+ versions. |
| `error_text(code: i32) -> str` | Owned `mpv_error_string` copy (`"success"`, `"option not found"`, ...). |
| `Player.open(options: [(str, str)]) -> Result<Player, PlayerError>` | Create handle, apply `SAFE_DEFAULTS` then `options` in order, initialise. On failure closes handle and returns `Err` with the mpv code/text. Caller options (built-in defaults → validated `mpv.conf` → CLI) therefore win in order. |
| `Player.close(move p: Player)` | `mpv_terminate_destroy`, consuming `Player`. |
| `Player.client_name(p) -> str` | Owned `mpv_client_name` (needed for `script-binding <name>/...` and `script-message-to <name>`). Observed `"main"` on mpv 0.42. |
| `Player.set_property(p, name, value) -> i32` | `mpv_set_property_string`; 0 on success, negative mpv error otherwise. |
| `Player.get_property(p, name) -> Option<str>` | `mpv_get_property_string` copied and freed; `.None` if missing/unavailable/error. |
| `Player.observe(p, id: u64, name: str, format: i32) -> i32` | Observe property under caller token `id`. Use `FORMAT_STRING` (text events), `FORMAT_DOUBLE` (number events), `FORMAT_NONE` (unset/change notification). Also decodes observed `FORMAT_INT64` / `FORMAT_FLAG` as `Number`. |
| `Player.unobserve(p, id: u64) -> i32` | Remove observations for `id`; returns removed count (>= 0) or error. |
| `Player.command(p, args: [str]) -> i32` | `mpv_command` positional args; 0/positive success, negative mpv error. |
| `Player.command_bytes(p, before: [str], value: [u8], after: [str]) -> i32` | Same, with one argument as raw bytes (non-UTF-8 Linux paths); NUL in an argument returns `ERROR_INVALID_PARAMETER`. |
| `Player.hook(p, id: u64, name: str) -> i32` | `mpv_hook_add` (priority 0) with userdata token `id`. |
| `Player.proceed(p, hook: u64) -> i32` | `mpv_hook_continue(hook_id)` after `Event.Hook`. |
| `Player.overlay(p, ass: str, res_y: u64) -> i32` | `osd-overlay` node map id=1, format `ass-events` (empty `ass` -> `none`), `res_x=0`, `res_y`, `hidden=false`, `compute_bounds=false`. Returns raw mpv status. |
| `Player.measure(p, ass: str, res_y: u64) -> (Bounds, i32)` | Hidden id=2 overlay with `hidden=true` + `compute_bounds=true`, then clears id=2 with format `none`; returns `(bounds, status)`. Bounds are zeros if mpv returns no rectangle or fails. |
| `Player.wait(p, timeout: f64) -> Event` | `mpv_wait_event` (seconds; negative = infinite, 0 = poll), decoded into owned `Event`. |
| `Player.poll(p) -> Event` | `wait(0.0)`. |

`osd-overlay` is called through `mpv_command_node` with the named-argument node map
`{name, id, format, data, res_x, res_y, hidden, compute_bounds}` (the `name` key carries
`"osd-overlay"`, mpv's backwards-compatible fallback for `_name`). The `mpv_node_list`, eight
nodes and eight key pointers are built in one `malloc` block; data/keys come from a short-lived
arena; the result node is freed with `mpv_free_node_contents` after copying bounds `x0/y0/x1/y1`.

## Observed headless behavior (mpv 0.42.0 local; CI libmpv 0.37, `vo=null ao=null idle=yes`)

Covered by `src/mpv_tests.blood`:

- Safe defaults read back as properties: `config=no`, `load-scripts=no`, `ytdl=no`,
  `tls-verify=yes`; caller options follow in order (e.g. `volume=30, volume=55` gives 55;
  `ytdl=yes` overrides the default).
- `open` error codes: unknown option `-5` (`ERROR_OPTION_NOT_FOUND`), invalid option value `-7`
  (`ERROR_OPTION_ERROR`), NUL in option name `-4` (`ERROR_INVALID_PARAMETER`).
- Property errors: missing property get `.None`, set `-8`; invalid value `volume=not-a-number`
  returns `-9` (`ERROR_PROPERTY_FORMAT`); NUL names/values return `-4` / `.None`.
- Commands: unknown command name returns `-4`; failing command body (`set` bad property/value)
  returns `-12`; NUL arg returns `-4`. `define-section` / `enable-section` / `disable-section`
  with `MBTN_LEFT script-binding <client>/press` are accepted (0).
- Observation: initial events are delivered (`pause` text `no`, `volume` number `100`,
  `mute` text `no`, `duration` `Unset` while idle); text/number changes arrive with the token;
  `unobserve` returns 1 and stops events. Observing a missing property returns 0 and can be
  unobserved; invalid observe format returns `-9`; NUL name returns `-4`. mpv coalesces pending
  property changes, so drain initial events before changing a property if exact values matter.
- Client messages are enabled by default: `script-message-to <client_name> hello world` and
  `script-message ping 1` both produce `Event.Message([...])` with owned args.
- Generated media `av://lavfi:sine=duration=0.2` works headless: `Loaded`,
  `PlaybackRestart`, `Ended(Finished)`. Missing file gives `Ended(Failed("loading failed"))`.
  Seek gives `Seeked` + `PlaybackRestart`; `stop` gives `Ended(Stopped)`; `quit` gives
  `Ended(Quit)` then `Shutdown`. The `on_load` hook gives `Event.Hook(id, hook_id)`; `proceed`
  returns 0 and playback continues to `Finished`.
- `osd-overlay` through `command_node` is accepted with `vo=null`: visible overlay returns 0,
  clear (`none`) returns 0, and `measure` returns status 0. On this machine `measure` of
  `Hello` at `res_y=720` produced bounds `16,18,704,57` from mpv's fallback canvas; the test
  asserts only the stable shape (positive width/height inside the canvas), not version-specific
  pixel values. An empty measure yields zero bounds. NUL in ASS data returns `-4`.
- Error strings may vary slightly across libmpv versions; tests assert the code mappings and
  non-empty text where appropriate.

## Notes / gaps

- `src/mpv.blood` is the only raw-FFI module and is used by the full runtime (`player.blood`,
  `overlay.blood`, `input.blood`, `main.blood`); see [`RUNTIME.md`](RUNTIME.md). It is not a
  standalone stub.
- No async command/property APIs, no log-message requests, no custom `mpv_create_client`
  handles and no render API. Non-UTF-8 paths use `Player.command_bytes`; there is no raw-bytes
  option helper yet. Additional raw symbols must be added to both `mpv.Lib` and the
  `package.blood` `ffi.symbols` allowlist. MPRIS deliberately adds none.
- Event ids not modelled explicitly (e.g. `EVENT_START_FILE`, video/audio reconfig) decode to
  `Event.Other`.
- The repository's `blood-lint.json` may carry an `unwired_export` allowance for public helper
  APIs; these are library-facing wrappers (several are covered by tests or kept for future
  integration), not a sign that the binding layer is unused. The runtime calls into `mpv.Lib`
  through `Player`.
- Blood 0.0.26 test runner note: native test processes that only use pure logic are given a
  sanitised environment (without `LD_LIBRARY_PATH`) while tests using FFI/host effects inherit
  the host environment. Since the test binary links `libmpv.so.2`, tests in
  `src/mpv_tests.blood` (and other FFI tests) provide `mpv.Lib` / `std.Unsafe` (directly or
  through `api_version()` / `Player`) so they run with the host `LD_LIBRARY_PATH`. The full
  suite is **289 tests** in `src/*_tests.blood` (ASan/UBSan runs pass locally on Linux; macOS and
  Windows build/test in CI; MPRIS tests are
  in `src/mpris_tests.blood` and add no FFI symbols).
