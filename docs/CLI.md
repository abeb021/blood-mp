# CLI and configuration

This document describes the command-line interface (`src/cli.blood`) and configuration handling
(`src/config.blood`) of `blood-mp`. Both modules are pure Blood (std only, no mpv/FFI); `main.blood`
wires them to libmpv later.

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

### Our options

| Option | Meaning |
| --- | --- |
| `-h`, `--help` | Print help and exit. |
| `-V`, `--version` | Print the version and exit. |
| `--config-dir <DIR>` | Use `<DIR>` for `config.conf`, `mpv.conf`, `input.conf`. |
| `--config-dir=<DIR>` | Same, `=` form. |
| `--no-config` | Ignore all configuration files. |

Details:

- `--help` wins over `--version` if both are present (`Cli.action()` returns `.Help`).
- Duplicate `--config-dir` uses the last value.
- The separate-value form (`--config-dir DIR`) rejects an empty value or a value starting with `-`
  as a missing value. Use `--config-dir=DIR` for directories with unusual names (for example
  `--config-dir=--strange` or `--config-dir=-local`).
- `--no-config` and `--config-dir` can both be given; main ignores the directory when
  `no_config` is true.
- `--config-dir=` (empty value) is an error.
- Values are literal: no `~` expansion, no quote stripping, no trimming.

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
- **Policy decision:** unknown but well-formed options are accepted and passed through to mpv (like mpv's own command line), not rejected. A security denylist rejects dangerous options instead.

### Security denylist

Denied options are rejected at parse time with `CliError.DeniedOption` (never collected for
libmpv). Matching is case-sensitive on the canonical name (leading `--` and `no-` removed):

- `run`
- `script`, `scripts`, `script-opts`
- `input-ipc-server`, `input-ipc-client`
- `log-file`
- `config`, `config-dir`
- `load-scripts`, `load-commands`, `load-osd-console`, `load-auto-profiles`
- `include`, `input-conf`
- `ytdl` and any `ytdl-*` option (for example `ytdl-format`, `ytdl-raw-options`)
- `dump-stats`

Rules:

- The `no-` / `--no-...` form of a denied option is denied as well (`--no-script`).
- The `-append` form of a denied name is denied as well (`--script-opts-append`,
  `--scripts-append`, `--log-file-append`).
- Our own `--config-dir` / `--no-config` flags are parsed before pass-through and are not affected;
  `--no-config-dir` is denied as a pass-through.
- `--sub-file` (and other subtitle/media file options) is intentionally allowed: external subtitle
  files are normal local input. `input-default-bindings` and `input-vo-keyboard` are allowed.
- Rationale: blocking external commands (`run`), scripts, IPC, arbitrary log/config file
  I/O/loading, and URL downloader hooks by default (see `AGENTS.md` / `docs/RESEARCH.md`).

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

`CliError.exit_code()` is `2` (bad command line). Planned exit-code contract for `main`: `0` normal
/ help / version, `1` file or load failure, `2` bad CLI, `3` libmpv init failure, `4` mpv stopped
early. Bad CLI errors are reported on stderr before any player/FFI setup.

## Configuration

### Directory resolution

1. Explicit `--config-dir` (if non-empty).
2. `$XDG_CONFIG_HOME/blood-mp` if `XDG_CONFIG_HOME` is non-empty and absolute (relative values are
   ignored per XDG Base Directory spec).
3. `$HOME/.config/blood-mp` if `HOME` is non-empty.
4. Otherwise `None` (no config directory; defaults only).

`--no-config` disables loading all three files regardless of directory resolution.

Files under the resolved directory:

| File | Owner / handling |
| --- | --- |
| `config.conf` | Ours: parsed/updated by `src/config.blood`. |
| `mpv.conf` | Optional mpv-native options; only its path is prepared for libmpv, not parsed here. |
| `input.conf` | Optional mpv-native key bindings; only its path is prepared, not parsed here. |

`ConfigPaths.at(dir)` builds the three paths. `ConfigPaths.optional(paths)` checks existence and
returns `(mpv.conf path, input.conf path)` with `None` for missing files. Missing `config.conf` is
not an error (`Config.load` returns an empty config).

### `config.conf` format

UTF-8 text, one `key=value` per line (a leading UTF-8 BOM is ignored; LF and CRLF work):

```ini
# blood-mp settings
; semicolon comments work too

ui-style=blood
ui-accent=DC1F3A
ui-scale=1.25
ui-visibility=auto
ui-hide-delay=1.5
sub-font=Noto Sans
sub-color=#FFFFFFFF
```

- Blank/whitespace-only lines are skipped.
- Comments are lines whose first non-whitespace character is `#` or `;`.
- **No inline comments:** `#` and `;` inside a value are literal data. `sub-font=Noto Sans #1`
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
- The schema is intentionally open: any syntactically valid key is stored and queryable, including
  future `ui-*` keys and mpv-style option names. Expected UI keys (owned by look/config UI later)
  include `ui-style`, `ui-accent`, `ui-text`, `ui-panel`, `ui-shade`, `ui-scale`, `ui-round`,
  `ui-line`, `ui-rows`, `ui-bevel`, `ui-stamp`, `ui-font`, `ui-hide-delay`, `ui-fade`,
  `ui-visibility`, `ui-hide`, plus subtitle keys such as `sub-scale`, `sub-font`, `sub-font-size`,
  `sub-color`, `sub-border-style`, `sub-outline-size`, `sub-shadow-offset`, and osd keys such as
  `osd-font`, `osd-font-size`.

### Getters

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
does not create parent directories.

## Examples

```sh
blood-mp movie.mkv
blood-mp first.mkv second.mkv third.mkv            # playlist in order
blood-mp --hwdec=auto-safe --no-osc movie.mkv
blood-mp movie.mkv --sub-file=subs/movie.en.srt    # options after inputs
blood-mp --config-dir ~/mpv-cfg movie.mkv
blood-mp --config-dir=/tmp/blood-mp --no-config -  # stdin movie, no config files
blood-mp -- -weird-file.mkv                        # file named -weird-file.mkv
blood-mp --help
blood-mp --version
```

Rejected examples (exit 2, stderr report):

```sh
blood-mp --script=/tmp/evil.lua          # DeniedOption (script)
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
- `Cli` fields: `inputs`, `options: Vec<PassOption>`, `config_dir: Option<str>`, `no_config`,
  `help`, `version`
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
