#!/usr/bin/env bash
# SC2016: Markdown code spans use literal backticks in single-quoted strings.
# SC2329: cleanup() runs from the EXIT trap (shellcheck false positive).
# shellcheck disable=SC2016,SC2329,SC2317,SC2329
# Format / input compatibility matrix for blood-mp (headless).
#
# Generates small fixtures from lavfi (testsrc2 + sine) in a temporary
# directory, runs the built binary with vo=null/ao=null and prints markdown
# tables with fixture specs, sizes, sha256, exit codes and results.
# Fixtures are never committed; encoders missing from ffmpeg are skipped
# rather than required (libx264 is preferred but mpeg4 is the fallback).
#
# Usage:
#   scripts/compat.sh [path/to/blood-mp]
#   BIN=build/blood-mp scripts/compat.sh
#
# Environment overrides:
#   BIN              blood-mp binary (default: <repo>/build/blood-mp)
#   FFMPEG_BIN       ffmpeg binary (default: ffmpeg from PATH)
#   COMPAT_TIMEOUT   per-run timeout in seconds (default: 20)
#   COMPAT_KEEP=1    keep the temporary fixture directory
set -euo pipefail

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

BIN_ARG=${BIN:-${1:-$ROOT/build/blood-mp}}
FFMPEG=${FFMPEG_BIN:-ffmpeg}
TIMEOUT_SECS=${COMPAT_TIMEOUT:-20}

BIN_PATH=$(command -v "$BIN_ARG" 2>/dev/null || true)
if [ -z "$BIN_PATH" ]; then
  printf 'compat: blood-mp binary not found/executable: %s\n' "$BIN_ARG" >&2
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
FFMPEG_PATH=$(command -v "$FFMPEG" 2>/dev/null || true)
if [ -z "$FFMPEG_PATH" ]; then
  printf 'compat: ffmpeg not found: %s\n' "$FFMPEG" >&2
  exit 2
fi
for cmd in timeout sha256sum awk; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf 'compat: required command not found: %s\n' "$cmd" >&2
    exit 2
  fi
done

TMP=""
cleanup() {
  local rc=$?
  set +e
  trap - EXIT INT TERM
  if [ -n "$TMP" ] && [ -d "$TMP" ]; then
    if [ "${COMPAT_KEEP:-0}" = "1" ]; then
      printf 'compat: kept fixtures in %s\n' "$TMP" >&2
    else
      rm -rf "$TMP"
    fi
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

TMP=$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-compat.XXXXXX")

FIXTURE_ROWS=()
CHECK_ROWS=()
ANY_FAIL=0
FIXTURE_FILES=()
VIDEO_FILE=""

VSRC="testsrc2=size=320x240:rate=24:duration=1"
ASRC="sine=frequency=440:sample_rate=48000:duration=1"

ENCODERS=$("$FFMPEG_PATH" -hide_banner -encoders 2>/dev/null || true)
has_enc() {
  printf '%s\n' "$ENCODERS" | awk -v name="$1" '$2 == name { found = 1 } END { exit(found ? 0 : 1) }'
}

gen_audio() {
  local out="$1"
  shift
  if "$FFMPEG_PATH" -hide_banner -loglevel error -y -f lavfi -i "$ASRC" "$@" "$out" 2>"$TMP/ffmpeg.err"; then
    return 0
  fi
  printf 'compat: ffmpeg failed generating %s:\n' "$(basename "$out")" >&2
  cat "$TMP/ffmpeg.err" >&2
  return 1
}

gen_av() {
  local out="$1"
  shift
  if "$FFMPEG_PATH" -hide_banner -loglevel error -y \
    -f lavfi -i "$VSRC" -f lavfi -i "$ASRC" "$@" -shortest "$out" 2>"$TMP/ffmpeg.err"; then
    return 0
  fi
  printf 'compat: ffmpeg failed generating %s:\n' "$(basename "$out")" >&2
  cat "$TMP/ffmpeg.err" >&2
  return 1
}

gen_video_only() {
  local out="$1"
  shift
  if "$FFMPEG_PATH" -hide_banner -loglevel error -y -f lavfi -i "$VSRC" -an "$@" "$out" 2>"$TMP/ffmpeg.err"; then
    return 0
  fi
  printf 'compat: ffmpeg failed generating %s:\n' "$(basename "$out")" >&2
  cat "$TMP/ffmpeg.err" >&2
  return 1
}

add_skip_row() {
  FIXTURE_ROWS+=("| $1 | $2 | — | — | — | skipped |")
}

test_fixture_file() {
  local label="$1" spec="$2" file="$3" rc=0 result="PASS" size sha
  if timeout "$TIMEOUT_SECS" "$BIN_PATH" --no-config --vo=null --ao=null "$file" \
    >"$TMP/last.out" 2>"$TMP/last.err"; then
    rc=0
  else
    rc=$?
  fi
  size=$(wc -c <"$file")
  size=${size//[[:space:]]/}
  sha=$(sha256sum "$file" | awk '{print $1}')
  if [ "$rc" -ne 0 ]; then
    result="FAIL"
    ANY_FAIL=1
    printf 'compat: %s failed with exit %s\n' "$label" "$rc" >&2
    tail -n 5 "$TMP/last.err" >&2 || true
  fi
  FIXTURE_ROWS+=("| $label | $spec | $size | $sha | $rc | $result |")
}

test_virtual() {
  local label="$1" spec="$2" input="$3" rc=0 result="PASS"
  if timeout "$TIMEOUT_SECS" "$BIN_PATH" --no-config --vo=null --ao=null "$input" \
    >"$TMP/last.out" 2>"$TMP/last.err"; then
    rc=0
  else
    rc=$?
  fi
  if [ "$rc" -ne 0 ]; then
    result="FAIL"
    ANY_FAIL=1
    printf 'compat: %s failed with exit %s\n' "$label" "$rc" >&2
    tail -n 5 "$TMP/last.err" >&2 || true
  fi
  FIXTURE_ROWS+=("| \`$label\` | $spec | — | — | $rc | $result |")
}

run_check() {
  local label="$1" detail="$2" expected="$3" rc=0 result="PASS"
  shift 3
  if timeout "$TIMEOUT_SECS" "$@" >"$TMP/last.out" 2>"$TMP/last.err"; then
    rc=0
  else
    rc=$?
  fi
  if [ "$rc" -ne "$expected" ]; then
    result="FAIL"
    ANY_FAIL=1
    printf 'compat: check "%s" exited %s (expected %s)\n' "$label" "$rc" "$expected" >&2
    tail -n 5 "$TMP/last.err" >&2 || true
  fi
  CHECK_ROWS+=("| $label | $detail | $expected | $rc | $result |")
}

skip_check() {
  CHECK_ROWS+=("| $1 | $2 | n/a | — | skipped |")
}

# --- virtual (no file) lavfi inputs -----------------------------------------
test_virtual "av://lavfi:testsrc2=duration=1" "lavfi virtual video source, 1s (default 320x240 25fps)" "av://lavfi:testsrc2=duration=1"
test_virtual "av://lavfi:sine=duration=1" "lavfi virtual audio source, 1s (default 440Hz 44.1kHz)" "av://lavfi:sine=duration=1"

# --- generated fixtures -----------------------------------------------------
# MP4 (H.264 preferred, MPEG-4 Part 2 fallback; AAC if available)
if has_enc libx264 || has_enc mpeg4; then
  if has_enc libx264; then
    VNAME="H.264"
    VARGS=(-c:v libx264 -pix_fmt yuv420p -preset ultrafast -crf 28)
  else
    VNAME="MPEG-4 Part 2"
    VARGS=(-c:v mpeg4 -q:v 5)
  fi
  if has_enc aac; then
    if gen_av "$TMP/sample.mp4" "${VARGS[@]}" -c:a aac -b:a 64k; then
      FIXTURE_FILES+=("$TMP/sample.mp4")
      VIDEO_FILE="$TMP/sample.mp4"
      test_fixture_file '`sample.mp4`' "MP4 ($VNAME + AAC), 320x240 24fps video + 440Hz 48kHz audio, 1s" "$TMP/sample.mp4"
    else
      add_skip_row '`sample.mp4`' "ffmpeg encode failed ($VNAME + AAC)"
    fi
  else
    if gen_video_only "$TMP/sample.mp4" "${VARGS[@]}"; then
      FIXTURE_FILES+=("$TMP/sample.mp4")
      VIDEO_FILE="$TMP/sample.mp4"
      test_fixture_file '`sample.mp4`' "MP4 ($VNAME, video only), 320x240 24fps video, 1s" "$TMP/sample.mp4"
    else
      add_skip_row '`sample.mp4`' "ffmpeg encode failed ($VNAME, video only)"
    fi
  fi
else
  add_skip_row '`sample.mp4`' "no H.264 or MPEG-4 Part 2 encoder in ffmpeg"
fi

# MKV (MPEG-4 Part 2 + MP3 / FLAC / Vorbis if available)
if has_enc mpeg4; then
  MKV_AARGS=()
  MKV_ANAME=""
  if has_enc libmp3lame; then
    MKV_AARGS=(-c:a libmp3lame -b:a 64k)
    MKV_ANAME="MP3"
  elif has_enc flac; then
    MKV_AARGS=(-c:a flac)
    MKV_ANAME="FLAC"
  elif has_enc libvorbis; then
    MKV_AARGS=(-c:a libvorbis -b:a 48k)
    MKV_ANAME="Vorbis"
  fi
  if [ -n "$MKV_ANAME" ]; then
    if gen_av "$TMP/sample.mkv" -c:v mpeg4 -q:v 5 "${MKV_AARGS[@]}"; then
      FIXTURE_FILES+=("$TMP/sample.mkv")
      if [ -z "$VIDEO_FILE" ]; then VIDEO_FILE="$TMP/sample.mkv"; fi
      test_fixture_file '`sample.mkv`' "Matroska (MPEG-4 Part 2 + $MKV_ANAME), 320x240 24fps + 440Hz audio, 1s" "$TMP/sample.mkv"
    else
      add_skip_row '`sample.mkv`' "ffmpeg encode failed (MPEG-4 Part 2 + $MKV_ANAME)"
    fi
  else
    if gen_video_only "$TMP/sample.mkv" -c:v mpeg4 -q:v 5; then
      FIXTURE_FILES+=("$TMP/sample.mkv")
      if [ -z "$VIDEO_FILE" ]; then VIDEO_FILE="$TMP/sample.mkv"; fi
      test_fixture_file '`sample.mkv`' "Matroska (MPEG-4 Part 2, video only), 320x240 24fps, 1s" "$TMP/sample.mkv"
    else
      add_skip_row '`sample.mkv`' "ffmpeg encode failed (MPEG-4 Part 2, video only)"
    fi
  fi
else
  add_skip_row '`sample.mkv`' "no MPEG-4 Part 2 encoder in ffmpeg"
fi

# WebM (VP8 + Vorbis / Opus if available)
if has_enc libvpx; then
  WEBM_AARGS=()
  WEBM_ANAME=""
  if has_enc libvorbis; then
    WEBM_AARGS=(-c:a libvorbis -b:a 48k)
    WEBM_ANAME="Vorbis"
  elif has_enc libopus; then
    WEBM_AARGS=(-c:a libopus -b:a 48k)
    WEBM_ANAME="Opus"
  fi
  if [ -n "$WEBM_ANAME" ]; then
    if gen_av "$TMP/sample.webm" -c:v libvpx -b:v 120k "${WEBM_AARGS[@]}"; then
      FIXTURE_FILES+=("$TMP/sample.webm")
      test_fixture_file '`sample.webm`' "WebM (VP8 + $WEBM_ANAME), 320x240 24fps + 440Hz audio, 1s" "$TMP/sample.webm"
    else
      add_skip_row '`sample.webm`' "ffmpeg encode failed (VP8 + $WEBM_ANAME)"
    fi
  else
    if gen_video_only "$TMP/sample.webm" -c:v libvpx -b:v 120k; then
      FIXTURE_FILES+=("$TMP/sample.webm")
      test_fixture_file '`sample.webm`' "WebM (VP8, video only), 320x240 24fps, 1s" "$TMP/sample.webm"
    else
      add_skip_row '`sample.webm`' "ffmpeg encode failed (VP8, video only)"
    fi
  fi
else
  add_skip_row '`sample.webm`' "no VP8 (libvpx) encoder in ffmpeg"
fi

# WAV (PCM s16le)
if gen_audio "$TMP/sample.wav" -c:a pcm_s16le; then
  FIXTURE_FILES+=("$TMP/sample.wav")
  test_fixture_file '`sample.wav`' "WAV (PCM s16le, audio only), 440Hz 48kHz mono, 1s" "$TMP/sample.wav"
else
  add_skip_row '`sample.wav`' "ffmpeg encode failed (PCM s16le)"
fi

# FLAC
if has_enc flac; then
  if gen_audio "$TMP/sample.flac" -c:a flac; then
    FIXTURE_FILES+=("$TMP/sample.flac")
    test_fixture_file '`sample.flac`' "FLAC (audio only), 440Hz 48kHz mono, 1s" "$TMP/sample.flac"
  else
    add_skip_row '`sample.flac`' "ffmpeg encode failed (FLAC)"
  fi
else
  add_skip_row '`sample.flac`' "no FLAC encoder in ffmpeg"
fi

# MP3
if has_enc libmp3lame; then
  if gen_audio "$TMP/sample.mp3" -c:a libmp3lame -b:a 64k; then
    FIXTURE_FILES+=("$TMP/sample.mp3")
    test_fixture_file '`sample.mp3`' "MP3 (MPEG audio, audio only), 440Hz 48kHz mono, 1s" "$TMP/sample.mp3"
  else
    add_skip_row '`sample.mp3`' "ffmpeg encode failed (MP3)"
  fi
else
  add_skip_row '`sample.mp3`' "no MP3 (libmp3lame) encoder in ffmpeg"
fi

# --- input handling checks --------------------------------------------------
run_check 'missing file' '`--no-config --vo=null --ao=null /nonexistent/blood-mp-no-such-file.mp4`' 1 \
  "$BIN_PATH" --no-config --vo=null --ao=null /nonexistent/blood-mp-no-such-file.mp4
run_check 'unknown option' '`-x`' 2 "$BIN_PATH" -x

if [ -n "$VIDEO_FILE" ]; then
  run_check 'playlist: missing then valid' \
    "\`/nonexistent/blood-mp-no-such-file.mp4\` + \`$(basename "$VIDEO_FILE")\`" 0 \
    "$BIN_PATH" --no-config --vo=null --ao=null \
    /nonexistent/blood-mp-no-such-file.mp4 "$VIDEO_FILE"
else
  skip_check 'playlist: missing then valid' "no generated video fixture"
fi

if [ "${#FIXTURE_FILES[@]}" -ge 2 ]; then
  second="${FIXTURE_FILES[1]}"
  run_check 'playlist: two valid files' \
    "\`$(basename "${FIXTURE_FILES[0]}")\` + \`$(basename "$second")\`" 0 \
    "$BIN_PATH" --no-config --vo=null --ao=null "${FIXTURE_FILES[0]}" "$second"
else
  skip_check 'playlist: two valid files' "fewer than two generated fixtures"
fi

if [ -n "$VIDEO_FILE" ] && [ -f "$TMP/sample.wav" ] && [ -f "$TMP/sample.flac" ]; then
  run_check 'repeated list option' \
    "\`--audio-file=sample.wav --audio-file=sample.flac $(basename "$VIDEO_FILE")\`" 0 \
    "$BIN_PATH" --no-config --vo=null --ao=null \
    --audio-file="$TMP/sample.wav" --audio-file="$TMP/sample.flac" "$VIDEO_FILE"
else
  skip_check 'repeated list option' "needs video + WAV + FLAC fixtures"
fi

# --- report -----------------------------------------------------------------
printf '| Input / fixture | Spec | Size (B) | SHA-256 | Exit | Result |\n'
printf '|---|---|---:|---|---:|---|\n'
for row in "${FIXTURE_ROWS[@]}"; do
  printf '%s\n' "$row"
done
printf '\n'
printf '| Check | Arguments | Expected exit | Exit | Result |\n'
printf '|---|---|---:|---:|---|\n'
for row in "${CHECK_ROWS[@]}"; do
  printf '%s\n' "$row"
done

printf 'compat: completed (see tables above)\n' >&2
exit "$ANY_FAIL"
