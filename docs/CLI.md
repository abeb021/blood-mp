# CLI and configuration

This document describes the command-line interface (`src/cli.blood`) and configuration handling
(`src/config.blood`) of `blood-mp`. Both modules are pure Blood (std only, no mpv/FFI);
`src/main.blood` and `src/player.blood` wire them to the runtime and live configuration reload
(see [`RUNTIME.md`](RUNTIME.md)).

## Usage

```text
blood-mp [options] [--] [FILE|URL ...]
```

- Every positional argument is an input: a local file, URL, or `-` for stdin. Multiple inputs form
  an ordered playlist.
- Options may appear before or after positionals (mpv-style). `--` ends option parsing: everything
  after it is positional, including `-foo` and `--help`. A second `--` after the first is a
  positional input.
- `-` is always positional (stdin), even before `--`.
- Positional inputs are preserved as raw bytes for libmpv (`Cli.inputs_raw`), so Linux filenames
  that are not valid UTF-8 still load (`player.open_raw` uses `Player.command_bytes`). Option
  tokens must be valid UTF-8; a non-UTF-8 argument that does not start with `-` (or is `-`) is
  accepted as a positional input.

### Our options

| Option | Meaning |
| --- | --- |
| `-h`, `--help` | Print help and exit. |
| `-V`, `--version` | Print the version and exit. |
| `--config-dir <DIR>` | Use `<DIR>` for `config.conf` and optional `mpv.conf`. |
| `--config-dir=<DIR>` | Same, `=` form. |
| `--no-config` | Ignore `config.conf` and `mpv.conf`; disable config live reload and settings-panel persistence. |

Details:

- `--help` wins over `--version` if both are present (`Cli.action()` returns `.Help`).
- Duplicate `--config-dir` uses the last value.
- The separate-value form (`--config-dir DIR`) rejects an empty value or a value starting with `-`
  as a missing value. Use `--config-dir=DIR` for directories with unusual names (for example
  `--config-dir=--strange` or `--config-dir=-local`).
- `--no-config` and `--config-dir` can both be given; main ignores the directory when
  `no_config` is true.
- `--config-dir=` (empty value) is an error.
- Values are literal: no `~` expansion, no quote stripping, no trimming. (The in-player open
  prompt does expand a leading `~`; the CLI does not.)
- `input.conf` is never loaded by blood-mp (see [Configuration](#configuration)); `--input-conf` is
  denied as a pass-through option. If an `input.conf` file exists in the config directory at
  startup, blood-mp prints a warning that it is ignored.
- `--no-config` does **not** disable the resume store
  (`${XDG_STATE_HOME:-$HOME/.local/state}/blood-mp/resume.tsv`); resume prompts can still appear.
  Use a private `XDG_STATE_HOME` or remove the file to opt out.

### mpv pass-through options

Any other argument starting with `--` is parsed mpv-style and collected in order for libmpv:

| Form | Collected as |
| --- | --- |
| `--name=value` | `PassOption { name: "name", value: "value", bare: false, negated: false }` |
| `--name` | `PassOption { name: "name", value: "yes", bare: true, negated: false }` |
| `--no-name` | `PassOption { name: "name", value: "no", bare: true, negated: true }` |

- Values are everything after the first `=`; they may contain `=`, spaces, `#`, etc. and are not
  trimmed. `--name=` (empty value) is an error.
- Duplicates are preserved in command-line order (`Cli.options`), so repeated options such as
  `--volume=50 ... --volume=70` can be applied in sequence. `Cli.option(name)` returns the last
  value; `Cli.option_pairs()` returns ordered `(name, value)` pairs.
- Option names must match `[A-Za-z][A-Za-z0-9_-]*` (without the leading `--`). `--no-` is
  stripped for the canonical `name`; `--no-foo=bar` is rejected as malformed.
- **Policy decision:** unknown but well-formed options are accepted and passed through to mpv (like
  mpv's own command line), not rejected. A security denylist rejects dangerous options instead.
- **CLI-only aliases work:** `--sub-file`, `--audio-file`, `--external-file`,
  `--cover-art-file` and `--glsl-shader` are translated by the runtime to libmpv's list options
  (`sub-files`, `audio-files`, `external-files`, `cover-art-files`, `glsl-shaders`). Repeated
  list options (including these aliases) accumulate in command-line order instead of overwriting
  earlier values (applied post-init with `change-list <base> append`).
- `mpv.conf` options are applied between the built-in player defaults and CLI pass-through
  options, so CLI options win (see [Configuration](#configuration)).

### Security denylist

Denied options are rejected at parse time with `CliError.DeniedOption` (never collected for
libmpv). Matching uses the shared canonical name (trimmed, lowercased, leading `--` and `no-`
removed):

- `run`
- `script`, `scripts`, `script-opts`, `script-opt`
- `input-ipc-server`, `input-ipc-client`
- `log-file`
- `config`, `config-dir`
- `load-scripts`, `load-commands`, `load-console`, `load-osd-console`,
  `load-unsafe-playlists`, `load-stats-overlay`, `load-context-menu`, `load-select`,
  `load-positioning`, `load-auto-profiles` (and any `load-*` family option)
- `include`, `input-conf` (and `input-conf*`)
- `ytdl` and any `ytdl-*` option (for example `ytdl-format`, `ytdl-raw-options`)
- `dump-stats`
- `tls-verify` (CLI and `mpv.conf` alike; TLS verification cannot be disabled)

Rules:

- The `no-` / `--no-...` form of a denied option is denied as well (`--no-script`).
- mpv list-action suffixes are normalized before comparison: `-append`, `-add`, `-set`, `-pre`,
  `-toggle`, `-clr`, `-del` and `-remove` variants of a denied name are denied as well (for
  example `--script-opts-append`, `--scripts-add`, `--log-file-append`).
- mpv aliases are covered: `script-opt` (alias of `script-opts`), `load-console` and the
  deprecated `load-osd-console` are denied. Prefix families `script*`, `input-ipc*`,
  `ytdl*`, `input-conf*` and `load-*` are denied for every suffix.
- Our own `--config-dir` / `--no-config` flags are parsed before pass-through and are not affected;
  `--no-config-dir` is denied as a pass-through.
- `--sub-file` (and other subtitle/media file options) is intentionally allowed and works:
  external subtitle/audio files are normal local input. `input-default-bindings` and
  `input-vo-keyboard` are allowed.
- Rationale: blocking external commands (`run`), scripts, IPC, arbitrary log/config file
  I/O/loading, and URL downloader hooks by default (see `AGENTS.md` / `docs/RESEARCH.md`).
- `mpv.conf` is validated with the same canonical policy (including `tls-verify`); a file with
  any unsafe option is ignored with a warning (`blood-mp: ignoring <path>: unsafe option '<key>'`).

### Errors and exit behavior

Malformed input produces a typed `CliError`:

| Variant | Example | `message()` |
| --- | --- | --- |
| `UnknownOption { arg }` | `-x`, `-hV` | `unknown option '-x'` |
| `MissingValue { option }` | `--config-dir` at end, `--config-dir -h` | `--config-dir needs a value` |
| `EmptyValue { option }` | `--config-dir=`, `--foo=` | `--foo needs a non-empty value` |
| `InvalidOption { arg }` | `--=x`, `---foo`, `--no-foo=bar`, `--help=1` | `malformed option '...'` |
| `DeniedOption { name, arg }` | `--script=x.lua` | `option 'script' is not allowed for security reasons` |

`CliError.report()` formats the full stderr line:

```text
blood-mp: --config-dir needs a value
Try 'blood-mp --help' for more information.
```

`CliError.exit_code()` is `2` (bad command line). Actual exit-code contract for `main`:

- `0` — normal exit, `--help`, `--version` (also exit after a non-fatal command/config-reload
  error; the error is shown in the pill and the last error is printed to stderr at exit)
- `1` — playback/load failure or libmpv open failure
- `2` — bad CLI or configuration error (unreadable/malformed `config.conf` at startup, etc.)

There are no separate exit codes 3/4 (libmpv init and playback failures both map to 1). Bad CLI
errors are reported on stderr before any player/FFI setup; `config.conf` errors at startup are
also reported with the file path on stderr with exit code 2. A malformed `config.conf` change
detected during live reload does not exit: the previous config stays active, `Config error: ...`
is shown in the error pill, and the error clears once the file is valid again.

## Configuration

### Directory resolution

Default location by platform:

- Linux/Unix: `$XDG_CONFIG_HOME/blood-mp` (typically `~/.config/blood-mp`).
- macOS: `$HOME/Library/Application Support/blood-mp`.
- Windows: `%APPDATA%\blood-mp` (falling back to `%USERPROFILE%\AppData\Roaming\blood-mp`).

Resolution order (`Config.dir_from_os`):

1. Explicit `--config-dir` (if non-empty).
2. `$XDG_CONFIG_HOME/blood-mp` if `XDG_CONFIG_HOME` is non-empty and absolute (POSIX path on
   Linux/macOS; fully qualified Windows path on Windows; relative values are ignored).
3. Platform default: macOS/Linux `$HOME` path; Windows `APPDATA` (fully qualified), then
   `HOME`/`USERPROFILE` `AppData/Roaming`.
4. Otherwise `None` (no config directory; defaults only).

`--no-config` disables loading `config.conf` and `mpv.conf` regardless of directory resolution,
and disables live reload and settings-panel persistence.

Files under the resolved directory:

| File | Owner / handling |
| --- | --- |
| `config.conf` | Ours: parsed by `src/config.blood`; applied live (restart not needed), live-reloaded when edited (~750 ms poll), and written by the settings panel with comments preserved. |
| `mpv.conf` | Optional mpv-native options. Parsed and validated by blood-mp at startup, then applied between player defaults and CLI options (CLI wins). Profiles/sections are ignored; unsafe options cause the file to be ignored with a warning. Not live-reloaded. |
| `input.conf` | **Not loaded.** blood-mp uses its own input sections; `--input-conf` is denied and an existing file produces an ignore warning. |

`ConfigPaths.at(dir)` builds the three paths. `ConfigPaths.optional(paths)` checks existence and
returns `(mpv.conf path, input.conf path)` with `None` for missing files; `main` reads the
`mpv.conf` path only. Missing `config.conf` is not an error (`Config.load` returns an empty
config). Config reads are bounded; excessively large config files are rejected.

### `config.conf` format

UTF-8 text, one `key=value` per line (a leading UTF-8 BOM is ignored; LF and CRLF work):

```ini
# blood-mp settings
; semicolon comments work too

ui-style=crimson
ui-scale=1.25
ui-accent=E5383B
ui-hide-delay=2.5
ui-fade=0.18
ui-font=Noto Sans
ui-visibility=auto
sub-secondary=yes
sub-delay=0
```

- Blank/whitespace-only lines are skipped.
- Comments are lines whose first non-whitespace character is `#` or `;`.
- **No inline comments:** `#` and `;` inside a value are literal data. `ui-font=Noto Sans #1`
  has value `Noto Sans #1`. Put comments on their own lines.
- **No quote processing:** quotes are ordinary characters. Everything after the first `=` to the
  end of the line is the value.
- Whitespace around both key and value is trimmed (`  ui-scale = 1.5  ` gives key `ui-scale`,
  value `1.5`). Interior whitespace is kept. Empty values (`key=`) are allowed and stored as `""`.
- Keys must start with an ASCII letter and otherwise contain only ASCII letters, digits, `-`, `_`
  or `.`. Invalid keys, lines without `=`, and lines starting with `=` are rejected with a
  `ConfigError` carrying the 1-based line number (for example `line 4: expected key=value`).
- Duplicate keys are allowed; the **last** value wins. The entry keeps the position of the first
  occurrence in `Config.entries`.

### Supported keys

These `config.conf` keys are interpreted/applied by the player:

| Key | Behavior |
| --- | --- |
| `ui-style` | Theme preset: `blood` (default), `clean`, `minimal`, `contrast`, `crimson` (case-insensitive, trimmed; unknown/empty falls back to `blood`). Presets change palette colours/opacities only; layout/scale/fonts stay put. |
| `ui-accent` | Accent color as `RRGGBB` or `AARRGGBB` hex (optional `#`); the alpha byte is ignored and the RGB is used. Overrides the palette accent. |
| `ui-scale` | UI scale multiplier; finite positive values are clamped to `0.5..2.0` (applied after responsive fit). |
| `ui-hide-delay` | Seconds without activity before controls hide; finite values `>= 0` are clamped to `0..3600`. |
| `ui-fade` | Fade duration in seconds; finite values `>= 0` are clamped to `0..10`; `0` disables fade animation (the controller snaps). |
| `ui-font` | Body font family; trimmed non-empty strings only (mono font stays `Noto Sans Mono`). |
| `ui-visibility` | `auto` (default; starts hidden when opening media, then wakes on activity and hides after the delay), `always` (visible until explicitly hidden), `never` (only modal UI: panels/prompts/idle/error pill show). Unknown values -> `auto`. |
| `ui-hide-previous`, `ui-hide-next`, `ui-hide-volume` | Boolean (`yes/no`, `true/false`, `on/off`, `1/0`, case-insensitive); default `no`; hide those bar controls. |
| `sub-font-size` | Subtitle font size, finite values clamped `0..200`; `0` resets to mpv's default (38). |
| `sub-background` | Boolean; `yes` sets mpv `sub-back-color=#000000B8` + `sub-border-style=background-box`; `no` sets transparent background + `outline-and-shadow`. |
| `sub-secondary` | Boolean; enables a secondary subtitle track (`secondary-sid`) for dual subtitles. |
| `sub-delay` | Subtitle delay in seconds, clamped `-10..10`; applied to mpv `sub-delay` and observed back for the badge. |

**Pass-through to mpv:** any other key starting with `sub-` or `osd-` is applied verbatim as an
mpv property at startup and on live reload (unknown mpv properties are ignored; for example
`sub-color`, `sub-border-style`, `sub-outline-size`, `osd-font`, `osd-font-size`). The
`sub-*` keys above are interpreted/mapped first; `sub-secondary` is handled by track selection,
not as a property.

**Ignored keys:** the schema is intentionally open: any syntactically valid key is stored and
queryable, but keys outside the supported list and the `sub-*`/`osd-*` pass-through family are
ignored by the player. In particular `ui-text`, `ui-panel`, `ui-shade`, `ui-round`, `ui-line`,
`ui-rows`, `ui-bevel`, `ui-stamp` and `ui-hide` are not implemented and produce no warning;
`ui-accent` and `ui-font` are applied but (unlike the 12 settings rows) are not editable from the
settings panel.

### Live reload and settings persistence

- `config.conf` is polled every `CONFIG_POLL_NS` = 750 ms while the player runs (unless
  `--no-config` / no config path). When the file text changes, it is reparsed and applied without
  restarting playback: theme/palette, visibility, hide flags, subtitle settings and any
  `sub-*`/`osd-*` properties are re-applied; pseudo-properties that disappeared from the file are
  reset (`sub-delay=0`, `sub-font-size=38`, `sub-background=no`); dual-subtitle state is
  re-synced.
- A parse/read error during reload keeps the previous configuration active and sets the error
  pill to `Config error: <message>` (or `Config error: cannot read <file>`); a valid file (or
  removing the file, which becomes an empty config) clears the config error and re-applies
  defaults. Startup errors are fatal with exit code 2.
- The settings panel (`F2`) persists each change to the resolved `config.conf` using
  `Config.set_key`, preserving comments, blank lines, unrelated lines, duplicate-key rules and
  line endings (CRLF/LF; BOM preserved), creating parent directories as needed. It updates the
  in-memory snapshot and `config_last_read` so its own write does not trigger a reload. If
  writing fails, the setting still applies in-session and the error pill shows the failure.
- With `--no-config` (or no resolvable config directory), edits still apply in-session but are not
  saved and no reload polling happens.
- `mpv.conf` is read only at startup; editing it requires restarting blood-mp.
- `ui-accent` and `ui-font` have no settings-panel rows; edit `config.conf` directly and the live
  reload picks them up.

### Getter helpers

| Call | Behavior |
| --- | --- |
| `Config.get(c, key)` | `Option<str>` (owned copy), `None` if missing. |
| `Config.contains(c, key)` | `bool`. |
| `Config.get_bool(c, key)` | Accepts `yes/no`, `true/false`, `on/off`, `1/0`, case-insensitive, trimmed. Invalid or missing -> `None`. |
| `Config.get_f64(c, key)` | Parses a float; invalid or missing -> `None`. |
| `Config.get_color(c, key)` | Parses `RRGGBB` or `AARRGGBB` hex (6 or 8 hex digits, optional leading `#`) to `u32`; invalid or missing -> `None`. |

The value parsers are also available directly as `Config.parse_bool`, `Config.parse_f64` and
`Config.parse_color`.

### Updating `config.conf` (comments-preserving)

`Config.set_key(text, key, value)` returns the updated text:

- The **last active** definition of `key` is replaced in place. Earlier duplicates and all commented
  lines (such as `# ui-scale=1`) are preserved. Commented-out settings never count as active.
- If no active definition exists, `key=value` is appended at the end.
- Comments, blank lines, unrelated lines and their order are kept.
- A leading BOM is preserved. Line endings are preserved: if the file contains `\r\n`, output uses
  CRLF; otherwise LF. (Mixed line endings normalize to CRLF if any CRLF is present.)
- Replacing a line preserves whether the file ended with a newline; an appended line always ends
  with a newline. An appended line to a file without a final newline is preceded by a newline.
- The replaced/appended line is written canonically as `key=value` (no surrounding whitespace).
- `key` must pass the key grammar and `value` must not contain CR or LF (`InvalidKeyName` /
  `InvalidValue` errors). Unknown keys are allowed.
- Values are written verbatim; because parsing trims values, pass already-trimmed values for a
  clean round-trip.

`set_key` is pure; use `Config.save(path, text)` to write it. `Config.load(path)` reads and parses a
file (missing file -> empty config; malformed file -> `ConfigError` with line number). `Config.save`
does not create parent directories; the runtime's `Session.persist_setting` does before saving and
records errors in the error pill. The settings panel and live reload both use these helpers.

### Resume store

Independent of `config.conf`, playback progress is stored in
`${XDG_STATE_HOME:-$HOME/.local/state}/blood-mp/resume.tsv` on Linux (an absolute
`XDG_STATE_HOME` is required; otherwise `$HOME/.local/state` is used),
`~/Library/Application Support/blood-mp/resume.tsv` on macOS, and
`%LOCALAPPDATA%\blood-mp\resume.tsv` on Windows (fallback `%USERPROFILE%\AppData\Local\blood-mp\resume.tsv`).
See [`RUNTIME.md`](RUNTIME.md#resume-store) for the save/prompt policy. `--no-config` does not
disable it.

## Examples

```sh
blood-mp movie.mkv
blood-mp first.mkv second.mkv third.mkv            # playlist in order
blood-mp --hwdec=auto-safe --no-osc movie.mkv
blood-mp movie.mkv --sub-file=subs/movie.en.srt    # options after inputs
blood-mp movie.mkv --sub-file=subs/en.srt --sub-file=subs/de.srt   # list options accumulate
blood-mp --audio-file=commentary.flac movie.mkv
blood-mp --config-dir ~/mpv-cfg movie.mkv
blood-mp --config-dir=/tmp/blood-mp --no-config -  # stdin movie, no config files
blood-mp -- -weird-file.mkv                        # file named -weird-file.mkv
blood-mp --help
blood-mp --version
```

In the player: `o` opens the in-window prompt for URLs, paths (with `~` expansion), folders and
M3U/M3U8 playlists; `F2`/`F3`/`F4` open Settings/Tracks/Dialogue search.

Rejected examples (exit 2, stderr report):

```sh
blood-mp --script=/tmp/evil.lua          # DeniedOption (script)
blood-mp --scripts-add=/tmp/evil.lua     # DeniedOption (scripts)
blood-mp --script-opt=a=b                # DeniedOption (script-opt alias)
blood-mp --run=sh                        # DeniedOption (run)
blood-mp --ytdl=yes                      # DeniedOption (ytdl)
blood-mp --config-dir                    # MissingValue
blood-mp --config-dir=                   # EmptyValue
blood-mp --hwdec=                        # EmptyValue
blood-mp --no-foo=bar                    # InvalidOption
blood-mp -x                              # UnknownOption
```

## Public API summary

`src/cli.blood` (namespace `blood_mp`):

- `Cli.parse(args: [str]) -> Cli fails { CliError }`
- `Cli.parse_bytes(args: [std.bytes.Bytes]) -> Cli fails { CliError }` (raw positional bytes;
  options must be UTF-8)
- `Cli` fields: `inputs: Vec<str>`, `inputs_raw: Vec<std.bytes.Bytes>`, `options: Vec<PassOption>`,
  `config_dir: Option<str>`, `no_config`, `help`, `version`
- `PassOption { name, value, bare, negated }`
- `CliError` variants: `UnknownOption`, `MissingValue`, `EmptyValue`, `InvalidOption`,
  `DeniedOption`; methods `message()`, `report()`, `exit_code()`
- `Cli.action() -> CliAction` (`.Play`, `.Help`, `.Version`), `Cli.is_help()`, `Cli.is_version()`,
  `Cli.is_play()`
- `Cli.option(name) -> Option<str>` (last value), `Cli.option_pairs() -> Vec<(str, str)>`
- `Cli.is_denied_option(name) -> bool`, `DENIED_OPTIONS`, `CLI_PROGRAM`, `CLI_VERSION`
- `Cli.help_text() -> str`, `Cli.version_text() -> str`

`src/config.blood` (namespace `blood_mp`):

- `Config.parse(text: str) -> Config fails { ConfigError }`
- `Config` field `entries: Vec<(str, str)>`; getters `get`, `contains`, `get_bool`, `get_f64`,
  `get_color`; `Config.parse_bool`, `Config.parse_f64`, `Config.parse_color`
- `Config.set_key(text, key, value) -> str fails { ConfigError }`
- `ConfigError` variants: `MissingEquals`, `EmptyKey`, `InvalidKey`, `InvalidKeyName`,
  `InvalidValue`; method `message()`
- `Config.dir_from(cli_dir, xdg_config_home, home) -> Option<str>`,
  `Config.dir(cli_dir) -> Option<str>` and `Config.default_dir() -> Option<str>` (need
  `std.sys.Env`); `ConfigPaths.at(dir) -> ConfigPaths`, `ConfigPaths.optional(paths)`
- `Config.file_exists(path)`, `Config.load(path)`, `Config.save(path, text)` (need `std.sys.Fs`)

Runtime config wiring lives in `src/main.blood`/`src/player.blood`:
`style_from_config`, `theme_from_config`, `theme_from_config_with_style`,
`apply_config_state`, `config_with`, `canonical_setting`, `setting_properties`,
`config_properties`, `apply_config_props`, `Session.persist_setting`,
`Session.maybe_reload_config`.
