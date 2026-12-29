# Dialogue study, subtitles and dual subtitles

blood-mp includes study tools built on the subtitle text already available for the current
media: a sidecar subtitle file next to a local file, or subtitle lines that mpv renders during
playback. The pure parsing/search logic lives in `src/subtitles.blood`; the runtime wiring is in
`src/player.blood`; the panel UI is in `src/controller.blood` (`F4`).

## Opening the panel

Press `F4` (or use the Tracks/Study panel toggles; `F2`/`F3`/`F4` switch between panels). The
panel shows a search input, a status line, a scrollable result list and a footer with the
keyboard hints. It closes with `F4` again, `Esc`, right-click, or when a result is jumped to.

While the study panel is open, typing goes through a dedicated mpv text input section:

| Key | Action |
| --- | --- |
| Printable keys, space | Append to the query (UTF-8 safe input) and refresh results |
| `Backspace` | Delete the last character and refresh results |
| `↑` / `↓` | Move the selected result (clamped to the result list) |
| `PgUp` / `PgDn` | Ignored in study (no paging) |
| `Enter` | Jump to the selected result and close the study panel |
| `r` / `R` | Replay the selected/current subtitle line |
| `l` / `L` | Toggle loop for the selected/current line |
| `Esc` | Close the panel (loop state is handled as described below) |
| `F2` / `F3` | Switch to Settings / Tracks (closes study); `F4` closes study |
| Click a result | Jump to that line and close the panel |

Outside the panel, `r` replays the current/last subtitle line, as described under
[Replay and loop](#replay-and-loop).

## Where subtitle lines come from

### 1. Sidecar subtitle files (local media, full-file search)

When a local media file loads, blood-mp looks in the media's own directory for a sidecar
subtitle file with a matching stem:

- Supported extensions: `.srt`, `.vtt`, `.ass`, `.ssa`, `.sub` (case-insensitive; binary `.sup`
  is not supported).
- **Exact matches come first**: `<stem>.srt`, `<stem>.vtt`, `<stem>.ass`, `<stem>.ssa`,
  `<stem>.sub` (sorted case-insensitively, then case-sensitively).
- Then **qualified variants**: any name beginning with `<stem>.` and ending in a supported
  subtitle extension, e.g. `Movie.en.srt`, `Movie.fr.srt`, `Movie.forced.ass`.
- Directory scanning only considers regular, non-hidden files directly in the media's directory
  (not subdirectories). The first candidate that parses to at least one cue is used; if it is
  empty or unreadable the next candidate is tried.
- Parsers normalize display text to a single line: ASS override blocks `{...}`, HTML/VTT tags,
  `\N`/`\n`/`\h` escapes, line breaks and common HTML entities are normalized; whitespace runs
  collapse. At most 5000 cues are kept (512 bytes of text per cue).
- Sidecar cues are loaded for search only — blood-mp does not inject the sidecar into mpv
  playback. To display an external subtitle file, use mpv's own loading such as
  `--sub-file=path/to/file.srt`.
- URLs, stdin and pseudo-paths (`av://...`, `lavfi://...`) never load a sidecar.

Status text when a sidecar is used: `Loaded N lines from <filename>`.

### 2. Live capture of embedded/rendered subtitles

If no sidecar is found (or the media is not a local file), blood-mp captures the subtitle text
mpv reports through `sub-text`, with timing from `sub-start`/`sub-end` (and `time-pos` as a
fallback):

- A line is added when non-empty subtitle text is observed; repeated identical text within
  50 ms is deduplicated.
- The cue's start/end are updated as `sub-start`/`sub-end` arrive for the active line, and the
  cue is finalized when the subtitle text becomes empty or unset.
- Captured lines are kept in playback order up to 5000 cues (oldest dropped first). Once a
  sidecar has been loaded for the media, live capture does not append duplicate cues; sidecar
  remains the source.
- Capture only sees lines that are actually rendered during playback: to study an embedded
  subtitle track, play the file with the desired subtitle track enabled (e.g. use `F3` or `v`)
  and let the lines appear once. Lines before/after the played range are not in the list.
- If a sidecar is present, the status is the sidecar message above; otherwise the empty-query
  status is `Captured N live lines` (or `No subtitle lines available` when nothing has been
  captured yet).

Loading another path (or reloading the same path) clears the cue store, resets the study panel
query/results/loop, and reloads the sidecar for the new path.

## Search semantics

`subtitles.search` (used by the panel with a limit of 50 results) behaves as follows:

- **Empty query** (or only whitespace): browse mode — returns up to 50 cues ordered by start
  time. The status shows how many lines were loaded/captured.
- **Timestamp query**: `42`, `42:18`, `1:02:03`, `1:02:03.5` (and similar `h:mm:ss[.ms]` /
  `mm:ss[.ms]` forms) are treated as a time, not text. The result is at most one hit: the
  earliest cue in start-time order whose `end` is at or after that time. No such cue yields no
  matches.
- **Text query**: split on whitespace; every word must occur as a case-insensitive substring of
  the cue text (AND, word order independent). Results are ordered by cue start time (then
  original cue index).
- Maximum returned hits in the panel: 50 (the helper supports a default of 50 and hard cap of
  200).
- Status notes:
  - `N matches` when a query matches;
  - `No matches for "<query>"` when a non-empty query matches nothing (query capped at 32 bytes
    in the message);
  - `No subtitle lines available` when there are no cues yet (shown when opening study with an
    empty cue store);
  - `Loaded N lines from <file>` for a sidecar;
  - `Captured N live lines` for live capture;
  - load-time note (set when media loads, before the study panel refreshes its status):
    `No sidecar subtitles (.srt/.ass) — playing lines are captured live` for a non-local path or
    when no sidecar is found.

Matching is plain substring matching, not fuzzy or regex; ASS styling/positioning is stripped.

## Replay and loop

The "current study cue" is chosen in this order:

1. If the study panel is open with results, the selected result row;
2. otherwise the cue containing the current `time-pos` (last matching cue in file order);
3. otherwise the most recent cue that has started at or before `time-pos`;
4. otherwise the active live-captured line or the last captured line.

`r` (or `Enter` on a result) / replay behavior:

- **Jump** (`Enter` or click on a result): closes the panel and seeks to the result's start time
  (`seek <start> absolute+exact`).
- **Replay** (`r`): seeks to `max(0, cue.start - 0.25 s)` — a 250 ms lead-in — and resumes
  playback if paused. In the study panel `r` replays the selected result/current cue; outside
  the panel it replays the current/last cue.
- **Line loop** (`l` while study is open): toggles `study_loop_line`. When turned on it latches
  the current cue (selected result, or the current/last line). While looping, each event-loop
  tick re-seeks to the replay start (start − 0.25 s) if playback runs past `cue.end + 0.25 s` or
  was manually moved earlier than `cue.start − 1.0 s`. Turning `l` off clears the latch. If you
  close the panel while looping, the loop stays active until you reopen study and press `l` to
  turn it off, or load different media (which resets study state). The panel header shows
  `Loop line` while active.

## Dual subtitles and offsets

- **Tracks panel (`F3`) → Subtitles** lists an `Off` row followed by each subtitle track
  (when the file has subtitle tracks). Selecting a row sets mpv's `sid` (`no` for `Off`) and
  closes the panel.
- **Dual subtitles**: enable the `Dual subtitles` row in Settings (`F2`) or set
  `sub-secondary=yes` in `config.conf`. blood-mp picks the first subtitle track that is not the
  selected primary track and sets mpv's `secondary-sid` to it; it re-syncs when tracks change or
  a new subtitle track is picked. With only one subtitle track, the player shows
  `No second subtitle track` in the error pill; turning dual subtitles off clears it. There is
  no separate manual picker for the secondary track yet.
- **Subtitle delay**: `Alt`+`←` / `Alt`+`→` adjust `sub-delay` by ∓0.1 s (clamped ±10 s), as
  does the Settings row or `sub-delay=`; observed `sub-delay` updates the badge (`+0.3s` etc).
  `sub-delay=0` hides the badge.
- **Subtitle size/background**: `sub-font-size` (0 = mpv default 38) and `sub-background`
  (`yes` maps to `sub-back-color=#000000B8` + `sub-border-style=background-box`; `no` maps to
  transparent background + `outline-and-shadow`). Any other `sub-*`/`osd-*` key in `config.conf`
  is passed through to mpv.
- `v` toggles primary subtitle visibility; `j` cycles subtitle tracks; `a` cycles audio. Status
  badges show `CC` (subtitles visible with tracks), `CC off` (hidden), `CC2` (dual subtitles on)
  and the delay when non-zero.

## Known limits

- Embedded/container subtitle search is **live-capture only**: there is no demux/extraction of
  embedded subtitle streams, so a line must be rendered during playback before it can be
  searched. Sidecar files are searched in full.
- Sidecar discovery is local-directory only (no recursive search, no subtitle archives, no
  network sidecars).
- No OCR for image-based subtitles (PGS/VobSub), no fuzzy/regex search, no sentence audio
  mining/clipping, no subtitle editing or exporting.
- Panel shows at most 50 hits and is capped in rows by viewport height (12-row internal cap for
  mini panels); long lines are truncated with an ellipsis.
- Loop is per-line and resets only when toggled off or media changes; there is no A-B range loop
  or global loop-mode UI yet.
