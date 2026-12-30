#!/usr/bin/env bash
# shellcheck disable=SC2317,SC2329
# Headless Wayland GUI smoke test for blood-mp.
#
# Starts a private Xvfb + nested sway session (X11 backend, pixman software
# renderer), runs the real blood-mp binary with vo=wlshm, drives it with
# xdotool, captures the root window and asserts playback/pause/resume, the
# playlist toggle, clean quit, audio-only window creation and CLI exit codes.
#
# Usage:
#   scripts/gui-smoke.sh [path/to/blood-mp]
#   BLOOD_MP_BIN=build/blood-mp scripts/gui-smoke.sh
#
# Nothing here touches a live desktop session: all Wayland/X11 sockets live
# in a temporary directory and a private X display chosen at runtime.
set -euo pipefail
shopt -s nullglob

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BIN=${1:-${BLOOD_MP_BIN:-$ROOT/build/blood-mp}}
PIXDIFF="$ROOT/scripts/smoke/pixdiff.py"
WIDTH=1280
HEIGHT=720
CX=$((WIDTH / 2))
CY=$((HEIGHT / 2))

TMP=""
XVFB_PID=""
SWAY_PID=""
PLAYER_PID=""
DISPLAY_NUM=""
CAPTURE=""
LAST_DIFF=""

say() { printf '%s\n' "$*"; }
pass() { printf 'PASS: %s\n' "$*"; }
fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

cleanup() {
  local rc=$?
  set +e
  trap - EXIT INT TERM
  if [ -n "$PLAYER_PID" ] && kill -0 "$PLAYER_PID" 2>/dev/null; then
    kill "$PLAYER_PID" 2>/dev/null
    for _ in {1..20}; do
      kill -0 "$PLAYER_PID" 2>/dev/null || break
      sleep 0.05
    done
    kill -9 "$PLAYER_PID" 2>/dev/null
    wait "$PLAYER_PID" 2>/dev/null
  fi
  if [ -n "$SWAY_PID" ] && kill -0 "$SWAY_PID" 2>/dev/null; then
    kill "$SWAY_PID" 2>/dev/null
    for _ in {1..20}; do
      kill -0 "$SWAY_PID" 2>/dev/null || break
      sleep 0.05
    done
    kill -9 "$SWAY_PID" 2>/dev/null
    wait "$SWAY_PID" 2>/dev/null
  fi
  if [ -n "$XVFB_PID" ] && kill -0 "$XVFB_PID" 2>/dev/null; then
    kill "$XVFB_PID" 2>/dev/null
    wait "$XVFB_PID" 2>/dev/null
  fi
  if [ "$rc" -ne 0 ] && [ -n "$TMP" ] && [ -d "$TMP" ]; then
    printf '\n--- diagnostics (%s) ---\n' "$TMP" >&2
    for log in player.err player.out sway.log xvfb.log; do
      if [ -s "$TMP/$log" ]; then
        printf -- '--- %s ---\n' "$log" >&2
        tail -n 30 "$TMP/$log" >&2 || true
      fi
    done
  fi
  if [ -n "$TMP" ] && [ -d "$TMP" ]; then
    if [ "${SMOKE_KEEP:-0}" = "1" ]; then
      printf 'kept temp dir: %s\n' "$TMP" >&2
    else
      rm -rf "$TMP"
    fi
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# --- preconditions ---------------------------------------------------------
if [ ! -x "$BIN" ]; then
  printf 'gui-smoke: binary not found or not executable: %s\n' "$BIN" >&2
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
if [ ! -f "$PIXDIFF" ]; then
  printf 'gui-smoke: missing helper %s\n' "$PIXDIFF" >&2
  exit 2
fi

missing=()
for cmd in Xvfb sway swaymsg xdotool python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    missing+=("$cmd")
  fi
done
if ! command -v magick >/dev/null 2>&1 && ! command -v convert >/dev/null 2>&1; then
  missing+=("imagemagick")
fi
if command -v import >/dev/null 2>&1; then
  CAPTURE="import"
elif command -v magick >/dev/null 2>&1; then
  CAPTURE="magick"
elif command -v ffmpeg >/dev/null 2>&1 && ffmpeg -hide_banner -devices 2>/dev/null | grep -qw x11grab; then
  CAPTURE="ffmpeg"
else
  missing+=("imagemagick-or-ffmpeg-x11grab")
fi
if [ "${#missing[@]}" -gt 0 ]; then
  printf 'gui-smoke: missing required tools: %s\n' "${missing[*]}" >&2
  printf 'Install them first (Debian/Ubuntu: sudo apt-get install -y xvfb sway xdotool imagemagick python3 ffmpeg)\n' >&2
  exit 2
fi

# --- capture / comparison helpers -----------------------------------------
capture() {
  local out="$1"
  case "$CAPTURE" in
    import)
      import -display "$DISPLAY" -window root "$out"
      ;;
    magick)
      magick import -display "$DISPLAY" -window root "$out"
      ;;
    ffmpeg)
      ffmpeg -hide_banner -loglevel error -f x11grab -video_size "${WIDTH}x${HEIGHT}" \
        -i "$DISPLAY" -frames:v 1 -y "$out"
      ;;
    *)
      fail "no screenshot capture tool available"
      ;;
  esac
}

# assert_frames_differ LABEL MIN_MAE [ATTEMPTS]
# Captures two frames 0.35 s apart and retries until their MAE is >= MIN_MAE.
assert_frames_differ() {
  local label="$1" min_mae="$2" attempts="${3:-4}"
  local a="$TMP/${label}-a.png" b="$TMP/${label}-b.png"
  local out="" _
  for _ in $(seq 1 "$attempts"); do
    capture "$a"
    sleep 0.35
    capture "$b"
    if out=$(python3 "$PIXDIFF" "$a" "$b" --min-mae "$min_mae" 2>&1); then
      LAST_DIFF="$out"
      return 0
    fi
  done
  printf '%s\n' "$out" >&2
  return 1
}

# assert_frames_same LABEL MAX_MAE
# Captures two frames 0.40 s apart and requires their MAE to be <= MAX_MAE.
assert_frames_same() {
  local label="$1" max_mae="$2"
  local a="$TMP/${label}-a.png" b="$TMP/${label}-b.png"
  local out=""
  capture "$a"
  sleep 0.40
  capture "$b"
  if out=$(python3 "$PIXDIFF" "$a" "$b" --max-mae "$max_mae" 2>&1); then
    LAST_DIFF="$out"
    return 0
  fi
  printf '%s\n' "$out" >&2
  return 1
}

window_present() {
  swaymsg -t get_tree 2>/dev/null | python3 -c '
import json
import sys

try:
    tree = json.load(sys.stdin)
except Exception:
    sys.exit(1)

found = False


def walk(node):
    global found
    if node.get("app_id") == "blood-mp" or node.get("name") == "blood-mp":
        rect = node.get("rect") or {}
        if rect.get("width", 0) > 0 and rect.get("height", 0) > 0:
            found = True
    for child in node.get("nodes", []) + node.get("floating_nodes", []):
        walk(child)


walk(tree)
sys.exit(0 if found else 1)
'
}

# wait_window: waits up to 10 s for the blood-mp toplevel while checking the
# player process is still alive. Returns 1 on timeout.
wait_window() {
  local _
  for _ in $(seq 1 100); do
    if ! kill -0 "$PLAYER_PID" 2>/dev/null; then
      return 1
    fi
    if window_present; then
      return 0
    fi
    sleep 0.1
  done
  return 1
}

# wait_player_exit STEPS: waits STEPS * 0.1 s for the player to exit.
# Returns 124 if it is still alive, otherwise the player's exit status.
wait_player_exit() {
  local steps="$1" rc=0 _
  for _ in $(seq 1 "$steps"); do
    if ! kill -0 "$PLAYER_PID" 2>/dev/null; then
      break
    fi
    sleep 0.1
  done
  if kill -0 "$PLAYER_PID" 2>/dev/null; then
    return 124
  fi
  if wait "$PLAYER_PID"; then
    rc=0
  else
    rc=$?
  fi
  PLAYER_PID=""
  return "$rc"
}

start_player() {
  : >"$TMP/player.out"
  : >"$TMP/player.err"
  "$BIN" --no-config --vo=wlshm --ao=null --loop-file=inf --force-window=yes \
    --fullscreen=yes "$@" >"$TMP/player.out" 2>"$TMP/player.err" &
  PLAYER_PID=$!
}

# --- private Xvfb + nested sway session -----------------------------------
TMP=$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-gui-smoke.XXXXXX")
RUNTIME="$TMP/run"
mkdir -p "$RUNTIME" "$TMP/config" "$TMP/cache" "$TMP/state"
chmod 700 "$RUNTIME"

for n in $(seq 90 130); do
  if [ -e "/tmp/.X${n}-lock" ] || [ -S "/tmp/.X11-unix/X${n}" ]; then
    continue
  fi
  Xvfb ":$n" -screen 0 "${WIDTH}x${HEIGHT}x24" -nolisten tcp -ac >"$TMP/xvfb.log" 2>&1 &
  XVFB_PID=$!
  for _ in $(seq 1 50); do
    if [ -S "/tmp/.X11-unix/X$n" ] && kill -0 "$XVFB_PID" 2>/dev/null; then
      break
    fi
    if ! kill -0 "$XVFB_PID" 2>/dev/null; then
      break
    fi
    sleep 0.1
  done
  if [ -S "/tmp/.X11-unix/X$n" ] && kill -0 "$XVFB_PID" 2>/dev/null; then
    DISPLAY_NUM=$n
    break
  fi
  kill "$XVFB_PID" 2>/dev/null || true
  wait "$XVFB_PID" 2>/dev/null || true
  XVFB_PID=""
done
if [ -z "$DISPLAY_NUM" ]; then
  fail "could not start Xvfb on any display in :90..:130"
fi
export DISPLAY=":${DISPLAY_NUM}"
say "headless display: $DISPLAY (Xvfb ${WIDTH}x${HEIGHT})"

export XDG_RUNTIME_DIR="$RUNTIME"
export XDG_CONFIG_HOME="$TMP/config"
export XDG_CACHE_HOME="$TMP/cache"
export XDG_STATE_HOME="$TMP/state"
unset WAYLAND_DISPLAY SWAYSOCK
export WLR_BACKENDS=x11
export WLR_X11_OUTPUTS=1
export WLR_RENDERER=pixman

cat >"$TMP/sway.conf" <<EOF
output X11-1 resolution ${WIDTH}x${HEIGHT} position 0,0
xwayland disable
EOF
sway -c "$TMP/sway.conf" >"$TMP/sway.log" 2>&1 &
SWAY_PID=$!

WAYLAND_DISPLAY=""
SWAYSOCK=""
for _ in $(seq 1 100); do
  if ! kill -0 "$SWAY_PID" 2>/dev/null; then
    fail "sway exited during startup"
  fi
  if [ -z "$WAYLAND_DISPLAY" ]; then
    for s in "$RUNTIME"/wayland-*; do
      if [ -S "$s" ]; then
        WAYLAND_DISPLAY=${s##*/}
        break
      fi
    done
  fi
  if [ -z "$SWAYSOCK" ]; then
    for s in "$RUNTIME"/sway-ipc.*; do
      if [ -S "$s" ]; then
        SWAYSOCK=$s
        break
      fi
    done
  fi
  if [ -n "$WAYLAND_DISPLAY" ] && [ -n "$SWAYSOCK" ]; then
    export WAYLAND_DISPLAY SWAYSOCK
    if swaymsg -t get_version >/dev/null 2>&1; then
      break
    fi
  fi
  sleep 0.1
done
if [ -z "$WAYLAND_DISPLAY" ] || [ -z "$SWAYSOCK" ] || ! swaymsg -t get_version >/dev/null 2>&1; then
  fail "nested sway did not become ready (WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-unset})"
fi
pass "nested sway ready on $WAYLAND_DISPLAY with private X display $DISPLAY (capture: $CAPTURE)"

# --- main playback: window, pause/resume, playlist toggle, quit ------------
start_player 'av://lavfi:testsrc2=duration=20'
if ! wait_window; then
  fail "blood-mp window did not appear (or player exited early)"
fi
if ! kill -0 "$PLAYER_PID" 2>/dev/null; then
  fail "blood-mp process is not alive after window appeared"
fi
pass "window appeared (app_id=blood-mp) and process is alive"

if ! assert_frames_differ playback 0.0005 4; then
  fail "playback frames did not change before pause"
fi
pass "playing frames change (${LAST_DIFF})"

xdotool mousemove "$CX" "$CY"
sleep 0.2
xdotool click 1
sleep 0.45
if ! assert_frames_same paused 0.0005; then
  fail "frames kept changing after click-to-pause"
fi
pass "click center pauses playback (${LAST_DIFF})"

xdotool mousemove "$CX" "$CY"
sleep 0.15
xdotool click 1
sleep 0.45
if ! assert_frames_differ resumed 0.0005 4; then
  fail "frames stayed frozen after second click (resume)"
fi
pass "second click resumes playback (${LAST_DIFF})"

# Pause again so only the UI changes when toggling the playlist panel.
xdotool mousemove "$CX" "$CY"
sleep 0.15
xdotool click 1
sleep 0.45
capture "$TMP/tab-before.png"
xdotool mousemove "$CX" "$CY"
sleep 0.1
xdotool key --clearmodifiers Tab
sleep 0.45
capture "$TMP/tab-open.png"
if ! out=$(python3 "$PIXDIFF" "$TMP/tab-before.png" "$TMP/tab-open.png" --min-mae 0.0005 2>&1); then
  printf '%s\n' "$out" >&2
  fail "Tab did not change the rendered UI (playlist panel)"
fi
pass "Tab opens playlist panel (${out})"

xdotool mousemove "$CX" "$CY"
sleep 0.1
xdotool key --clearmodifiers Tab
sleep 0.45
capture "$TMP/tab-closed.png"
if ! out=$(python3 "$PIXDIFF" "$TMP/tab-before.png" "$TMP/tab-closed.png" --max-mae 0.002 2>&1); then
  printf '%s\n' "$out" >&2
  fail "second Tab did not restore the paused UI"
fi
pass "Tab closes playlist panel again (${out})"

xdotool mousemove "$CX" "$CY"
sleep 0.1
xdotool key --clearmodifiers q
if wait_player_exit 50; then
  rc=0
else
  rc=$?
fi
if [ "$rc" -eq 124 ]; then
  fail "player did not exit within 5s after pressing q"
fi
if [ "$rc" -ne 0 ]; then
  fail "player exited with status $rc after pressing q (expected 0)"
fi
pass "q quits player cleanly (exit 0)"

# --- audio-only input still creates a window -------------------------------
start_player 'av://lavfi:sine=duration=20'
if ! wait_window; then
  fail "audio-only input did not create a blood-mp window (or exited early)"
fi
if ! kill -0 "$PLAYER_PID" 2>/dev/null; then
  fail "audio-only player process exited unexpectedly"
fi
pass "audio-only input (lavfi sine) opens a window (force-window=yes)"
sleep 0.3
xdotool mousemove "$CX" "$CY"
sleep 0.3
capture "$TMP/audio.png"
xdotool key --clearmodifiers q
if wait_player_exit 50; then
  rc=0
else
  rc=$?
fi
if [ "$rc" -eq 124 ]; then
  fail "audio-only player did not exit within 5s after pressing q"
fi
if [ "$rc" -ne 0 ]; then
  fail "audio-only player exited with status $rc after pressing q (expected 0)"
fi
pass "audio-only window accepts q and exits 0"

# --- CLI exit codes (headless, no window) ----------------------------------
check_exit() {
  local label="$1" expected="$2"
  shift 2
  local rc=0
  if "$@" >/dev/null 2>&1; then
    rc=0
  else
    rc=$?
  fi
  if [ "$rc" -ne "$expected" ]; then
    printf 'FAIL: %s exited %s (expected %s)\n' "$label" "$rc" "$expected" >&2
    exit 1
  fi
  pass "CLI: $label exits $expected"
}

check_exit "--version" 0 "$BIN" --version
check_exit "unknown option -x" 2 "$BIN" -x
check_exit "missing media file" 1 "$BIN" --no-config --vo=null --ao=null /nonexistent/blood-mp-no-such-file
check_exit "headless lavfi playback" 0 "$BIN" --no-config --vo=null --ao=null 'av://lavfi:sine=duration=0.2'

say "GUI smoke test passed"
