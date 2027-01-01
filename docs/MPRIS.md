# MPRIS 2.2 and media-key integration

On Linux, blood-mp exports an **MPRIS 2.2** player on the D-Bus session bus so `playerctl`, desktop
media keys, status bars, lock screens and other MPRIS clients can control and observe playback
without focusing the window. The implementation is pure Blood in `src/mpris.blood` (D-Bus wire
encoding, SASL `EXTERNAL` handshake, `Hello`/`RequestName`, object dispatch and a ScreenSaver
inhibitor); it uses Blood's standard sockets/poll support and adds **no C/FFI symbols, no D-Bus
library and no new runtime dependency**.

> The MPRIS module and its test suite are in `src/mpris.blood`/`src/mpris_tests.blood`; the
> runtime integration (polling it from the event loop, mapping commands to player actions and
> keeping state in sync) is wired for the v0.1 release. This page documents that contract.

## Bus identity

| Item | Value |
| --- | --- |
| Bus name | `org.mpris.MediaPlayer2.blood_mp` |
| Object path | `/org/mpris/MediaPlayer2` |
| Interfaces | `org.mpris.MediaPlayer2`, `org.mpris.MediaPlayer2.Player`, `org.freedesktop.DBus.Properties` (and `org.freedesktop.DBus.Peer.Ping`) |
| Identity | `blood-mp` |
| DesktopEntry | `blood-mp` (matches `packaging/blood-mp.desktop`) |
| SupportedUriSchemes | `file`, `http`, `https` |
| SupportedMimeTypes | empty list |
| HasTrackList | `false` (no MPRIS TrackList interface) |

The session bus address is read from `DBUS_SESSION_BUS_ADDRESS` (supports
`unix:path=...` with optional extra comma-separated keys and percent escapes); when unset it
falls back to `$XDG_RUNTIME_DIR/bus`, then `/run/user/<uid>/bus`. Blood 0.0.26's standard
library only exposes path-based Unix sockets, so `unix:abstract=...` addresses are parsed but
not dialable and MPRIS stays disabled there. If no bus is reachable (or the bus connection
fails), the player runs normally without MPRIS; MPRIS is best-effort and never blocks or breaks
playback.

## Properties

### `org.mpris.MediaPlayer2` (root)

`CanQuit`, `Fullscreen` (writable), `CanSetFullscreen` (true), `CanRaise` (true),
`HasTrackList` (false), `Identity` (`blood-mp`), `DesktopEntry` (`blood-mp`),
`SupportedUriSchemes`, `SupportedMimeTypes`.

### `org.mpris.MediaPlayer2.Player`

| Property | Type | Notes |
| --- | --- | --- |
| `PlaybackStatus` | string | `Playing`, `Paused` or `Stopped` (unknown values reported as `Stopped`) |
| `LoopStatus` | string (writable) | `None`, `Track` or `Playlist` |
| `Rate` | double (writable) | playback rate, 0.01–100.0 advertised (`MinimumRate`/`MaximumRate`) |
| `Shuffle` | bool (writable) | shuffle state |
| `Metadata` | `a{sv}` | `mpris:trackid` (valid object path or `/org/mpris/MediaPlayer2/TrackList/NoTrack`), `mpris:length` (µs), `xesam:title`, `xesam:artist` (string array), `xesam:album`, `mpris:artUrl` |
| `Volume` | double (writable) | 0.0–1.0 (player scales mpv's 0–100 volume) |
| `Position` | int64 (read-only) | playback position in microseconds |
| `MinimumRate` / `MaximumRate` | double | 0.01 / 100.0 |
| `CanGoNext`, `CanGoPrevious`, `CanPlay`, `CanPause`, `CanSeek`, `CanControl` | bool | capability flags |

`Properties.Get` and `Properties.GetAll` work for both interfaces; `Properties.Set` accepts
`Fullscreen` (bool), `LoopStatus` (valid string), `Shuffle` (bool), `Volume` (double) and `Rate`
(double). Other properties return a D-Bus `PropertyReadOnly` error; unknown interfaces/properties
or malformed values return standard D-Bus errors.

`PropertiesChanged` signals are emitted for changed root/player properties (except `Position`,
which clients query directly). Metadata changes are emitted when the track/title/etc. changes.

## Methods

| Interface | Method | Behavior |
| --- | --- | --- |
| `org.mpris.MediaPlayer2` | `Raise` | Raise/activate the player window |
| `org.mpris.MediaPlayer2` | `Quit` | Quit blood-mp cleanly |
| `org.mpris.MediaPlayer2.Player` | `Play`, `Pause`, `PlayPause`, `Stop` | Playback control |
| `org.mpris.MediaPlayer2.Player` | `Next`, `Previous` | Playlist navigation |
| `org.mpris.MediaPlayer2.Player` | `Seek(x)` | Relative seek by `x` microseconds |
| `org.mpris.MediaPlayer2.Player` | `SetPosition(o, x)` | Absolute seek to `x` microseconds (track-id argument accepted) |
| `org.mpris.MediaPlayer2.Player` | `OpenUri(s)` | Open a URI/path |
| `org.freedesktop.DBus.Peer` | `Ping` | Standard ping |
| `org.freedesktop.DBus.Properties` | `Get`, `GetAll`, `Set` | Property access |

The pure dispatch layer maps these calls to typed `MprisCommand` values (`Play`, `Pause`,
`PlayPause`, `Next`, `Previous`, `Stop`, `Seek(i64)`, `SetPosition(f64)`, `SetVolume(f64)`,
`SetRate(f64)`, `SetFullscreen(bool)`, `Raise`, `Quit`, `LoopStatus(str)`, `Shuffle(bool)`,
`OpenUri(str)`). The runtime consumes them alongside mpv events, maps them to player
actions/mpv properties (for example seeking/loading/pausing and updating the controller state
so the overlay stays in sync), and feeds player state back through `Mpris.set_state` so
`PropertiesChanged` stays accurate. `OpenUri` loads the given URI or local path through the
player. `Quit` exits cleanly with the normal status code.

## ScreenSaver inhibition

While `PlaybackStatus` is `Playing`, the runtime asks
`org.freedesktop.ScreenSaver.Inhibit("blood-mp", "Playing media")` (best effort, waiting up to
about 300 ms for the cookie) and releases it with `UnInhibit(cookie)` when playback pauses or
stops. Errors from the ScreenSaver service are ignored; inhibition is optional.

If the session-bus connection drops, the player continues; MPRIS calls simply stop until the
process exits.

## Testing

`src/mpris_tests.blood` has 18 tests covering D-Bus header/field/basic type encoding, metadata
`a{sv}` encoding, `Get`/`GetAll`/`Set`, method dispatch, malformed/truncated frames, bus address
parsing, `PlayerState` helpers, `PropertiesChanged` selection (Position excluded) and a private
`dbus-daemon` integration test that starts a temporary session bus and exercises handshake,
property replies, commands and signals (skipped when `dbus-daemon` is unavailable). MPRIS is
part of the 301 test suite. MPRIS/D-Bus is Linux-only: macOS and Windows use mpv's native window
and `attach_mpris`/`mpris_tick` return early on non-Linux targets. The socketpair test skips on
Windows, where Blood's Unix-domain socket service fails `ENOSYS`.

## Known limits

- No MPRIS `TrackList` interface (`HasTrackList=false`).
- No writable `Position`; clients use `Seek`/`SetPosition`.
- `LoopStatus`/`Shuffle` depend on runtime mapping to mpv loop/shuffle state; there is no
  in-window loop-mode/shuffle UI yet.
- Only path-based session-bus sockets are dialable with Blood 0.0.26 (`unix:abstract=...` is
  not supported).
- Single session-bus name: another running MPRIS owner is not replaced.
