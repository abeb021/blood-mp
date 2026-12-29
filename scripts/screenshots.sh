#!/usr/bin/env bash
# Generate real UI screenshots + demo GIF of blood-mp under a headless
# Xvfb + nested sway session (vo=wlshm, 1280x720).
#
# Outputs into docs/screenshots (or OUT_DIR):
#   main.<ext>      playing testsrc2 with controls visible
#   playlist.<ext>  two-item playlist panel open (Tab)
#   idle.<ext>      idle window (no inputs, force-window=yes)
#   audio.<ext>     audio-only lavfi sine window
#   demo.gif        ~3.8 s animation: controls auto-hide, then wake on motion
# <ext> is webp when ImageMagick supports WebP, otherwise png.
#
# Usage:
#   scripts/screenshots.sh [path/to/blood-mp]
#   BIN=build/blood-mp OUT_DIR=docs/screenshots scripts/screenshots.sh
#
# Nothing is written outside OUT_DIR and a temporary directory; the live
# desktop session is never touched.
set -euo pipefail
shopt -s nullglob

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BIN=${BIN:-${1:-$ROOT/build/blood-mp}}
OUT_DIR=${OUT_DIR:-$ROOT/docs/screenshots}

WIDTH=1280
HEIGHT=720
CX=$((WIDTH / 2))
CY=$((HEIGHT / 2))
VIDEO_URL='av://lavfi:testsrc2=size=1280x720:rate=24:duration=20'
SECOND_URL='av://lavfi:smptebars=size=1280x720:rate=24:duration=20'
AUDIO_URL='av://lavfi:sine=duration=20'
DEMO_SECONDS_MS=3800
DEMO_WAKE_MS=3300
DEMO_SLOT_MS=140

TMP=""
XVFB_PID=""
SWAY_PID=""
PLAYER_PID=""
DISPLAY_NUM=""
CAPTURE=""
EXT=""
IM=()

say() { printf '%s\n' "$*"; }
fail() {
  printf 'screenshots: FAIL: %s\n' "$*" >&2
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
    if [ "${SCREENSHOTS_KEEP:-0}" = "1" ]; then
      printf 'screenshots: kept temp dir %s\n' "$TMP" >&2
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
  printf 'screenshots: binary not found or not executable: %s\n' "$BIN" >&2
  printf 'Build it first: blood build -o build/blood-mp\n' >&2
  exit 2
fi

missing=()
for cmd in Xvfb sway swaymsg xdotool python3 ffmpeg; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    missing+=("$cmd")
  fi
done
if command -v magick >/dev/null 2>&1; then
  IM=(magick)
elif command -v convert >/dev/null 2>&1 && command -v identify >/dev/null 2>&1; then
  IM=(convert)
else
  missing+=("imagemagick")
fi
if command -v import >/dev/null 2>&1; then
  CAPTURE="import"
elif [ "${#IM[@]}" -gt 0 ]; then
  CAPTURE="magick"
elif command -v ffmpeg >/dev/null 2>&1 && ffmpeg -hide_banner -devices 2>/dev/null | grep -qw x11grab; then
  CAPTURE="ffmpeg"
else
  missing+=("screenshot-capture-tool")
fi
if [ "${#missing[@]}" -gt 0 ]; then
  printf 'screenshots: missing required tools: %s\n' "${missing[*]}" >&2
  printf 'Install them first (Debian/Ubuntu: sudo apt-get install -y xvfb sway xdotool imagemagick ffmpeg python3)\n' >&2
  exit 2
fi

if "${IM[@]}" -list format 2>/dev/null | grep -qiE '^[[:space:]]*WEBP'; then
  EXT="webp"
else
  EXT="png"
fi

mkdir -p "$OUT_DIR"
for name in main playlist idle audio; do
  rm -f "$OUT_DIR/$name.webp" "$OUT_DIR/$name.png"
done
rm -f "$OUT_DIR/demo.gif"

# --- helpers ----------------------------------------------------------------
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

# Frame capture for the GIF: PPM avoids PNG compression latency so the import
# loop can keep up with ~7 fps at 1280x720.
capture_frame() {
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
        -i "$DISPLAY" -frames:v 1 -c:v ppm -f image2 -y "$out"
      ;;
    *)
      fail "no screenshot capture tool available"
      ;;
  esac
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

start_player() {
  : >"$TMP/player.out"
  : >"$TMP/player.err"
  "$BIN" --no-config --vo=wlshm --ao=null "$@" >"$TMP/player.out" 2>"$TMP/player.err" &
  PLAYER_PID=$!
}

stop_player() {
  if [ -n "$PLAYER_PID" ] && kill -0 "$PLAYER_PID" 2>/dev/null; then
    kill "$PLAYER_PID" 2>/dev/null || true
    for _ in {1..20}; do
      kill -0 "$PLAYER_PID" 2>/dev/null || break
      sleep 0.05
    done
    kill -9 "$PLAYER_PID" 2>/dev/null || true
    wait "$PLAYER_PID" 2>/dev/null || true
  fi
  PLAYER_PID=""
}

save_shot() {
  local name="$1" png="$TMP/$1.png" out size
  if [ "$EXT" = "webp" ]; then
    out="$OUT_DIR/$name.webp"
    "${IM[@]}" "$png" -strip -quality 82 "$out"
  else
    out="$OUT_DIR/$name.png"
    cp "$png" "$out"
  fi
  size=$(wc -c <"$out")
  size=${size//[[:space:]]/}
  say "wrote $out ($size bytes)"
}

# --- private Xvfb + nested sway session -----------------------------------
TMP=$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-screenshots.XXXXXX")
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
  fail "nested sway did not become ready"
fi
say "headless session ready ($DISPLAY, $WAYLAND_DISPLAY, capture=$CAPTURE, format=$EXT)"

# --- main: playing with controls visible -----------------------------------
start_player --loop-file=inf --force-window=yes --fullscreen=yes "$VIDEO_URL"
if ! wait_window; then fail "main: window did not appear"; fi
sleep 0.4
xdotool mousemove "$CX" "$CY"
sleep 0.6
capture "$TMP/main.png"
save_shot main
stop_player

# --- playlist: two-item playlist panel open --------------------------------
start_player --loop-file=inf --force-window=yes --fullscreen=yes "$VIDEO_URL" "$SECOND_URL"
if ! wait_window; then fail "playlist: window did not appear"; fi
sleep 0.4
xdotool mousemove "$CX" "$CY"
sleep 0.3
xdotool key --clearmodifiers Tab
sleep 0.5
capture "$TMP/playlist.png"
save_shot playlist
stop_player

# --- idle: no inputs --------------------------------------------------------
start_player --force-window=yes --fullscreen=yes
if ! wait_window; then fail "idle: window did not appear"; fi
sleep 0.4
xdotool mousemove "$CX" "$CY"
sleep 0.6
capture "$TMP/idle.png"
save_shot idle
stop_player

# --- audio-only: lavfi sine window -----------------------------------------
start_player --loop-file=inf --force-window=yes --fullscreen=yes "$AUDIO_URL"
if ! wait_window; then fail "audio: window did not appear"; fi
sleep 0.4
xdotool mousemove "$CX" "$CY"
sleep 0.6
capture "$TMP/audio.png"
save_shot audio
stop_player

# --- demo.gif: controls visible -> auto-hide -> wake on motion -------------
DEMO_FRAMES="$TMP/demo-frames"
mkdir -p "$DEMO_FRAMES"
start_player --loop-file=inf --force-window=yes --fullscreen=yes "$VIDEO_URL"
if ! wait_window; then fail "demo: window did not appear"; fi
sleep 0.5
xdotool mousemove "$CX" "$CY"
sleep 0.3

DEMO_EXT="ppm"
if [ "$CAPTURE" = "ffmpeg" ]; then
  DEMO_EXT="png"
  ffmpeg -hide_banner -loglevel error -y -f x11grab -framerate 7 \
    -video_size "${WIDTH}x${HEIGHT}" -i "$DISPLAY" -t 3.8 \
    "$DEMO_FRAMES/frame-%04d.png" &
  FF_PID=$!
  sleep 3.3
  xdotool mousemove $((CX + 10)) $((CY + 10))
  if ! wait "$FF_PID"; then
    fail "demo: ffmpeg x11grab recording failed"
  fi
  DEMO_FPS="7"
else
  DEMO_START=$(date +%s%N)
  WOKE=0
  I=1
  while :; do
    NOW=$(date +%s%N)
    ELAPSED_MS=$(( (NOW - DEMO_START) / 1000000 ))
    if [ "$ELAPSED_MS" -ge "$DEMO_SECONDS_MS" ]; then
      break
    fi
    if [ "$WOKE" -eq 0 ] && [ "$ELAPSED_MS" -ge "$DEMO_WAKE_MS" ]; then
      xdotool mousemove $((CX + 10)) $((CY + 10))
      WOKE=1
    fi
    capture_frame "$DEMO_FRAMES/frame-$(printf '%04d' "$I").$DEMO_EXT"
    I=$((I + 1))
    NOW=$(date +%s%N)
    NEXT=$(( DEMO_START + I * DEMO_SLOT_MS * 1000000 ))
    if [ "$NEXT" -gt "$NOW" ]; then
      SLEEP_S=$(awk -v ns="$((NEXT - NOW))" 'BEGIN { printf "%.3f", ns / 1000000000 }')
      sleep "$SLEEP_S"
    fi
  done
  DEMO_ELAPSED_MS=$(( ($(date +%s%N) - DEMO_START) / 1000000 ))
  FRAME_COUNT=$((I - 1))
  DEMO_FPS=$(awk -v n="$FRAME_COUNT" -v ms="$DEMO_ELAPSED_MS" 'BEGIN { if (ms <= 0) ms = 1000; printf "%.3f", n * 1000.0 / ms }')
fi
stop_player

ffmpeg -hide_banner -loglevel error -y -framerate "$DEMO_FPS" \
  -i "$DEMO_FRAMES/frame-%04d.$DEMO_EXT" \
  -vf "scale=600:-2:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=64:stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
  -loop 0 "$OUT_DIR/demo.gif"
GIF_SIZE=$(wc -c <"$OUT_DIR/demo.gif")
GIF_SIZE=${GIF_SIZE//[[:space:]]/}
say "wrote $OUT_DIR/demo.gif ($GIF_SIZE bytes, ${DEMO_FPS} fps source)"

# --- verify outputs (dimensions, non-blank pixels, total size) -------------
python3 - "$OUT_DIR" "$EXT" "${IM[@]}" <<'PY'
import os
import sys

out_dir, ext = sys.argv[1], sys.argv[2]
im = sys.argv[3:]
max_total = 3 * 1024 * 1024


def run_im(cmd):
    import subprocess

    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if res.returncode != 0:
        msg = res.stderr.decode("utf-8", errors="replace").strip()
        raise SystemExit(f"screenshots: failed to decode with ImageMagick: {msg}")
    return res.stdout


def decode_stats(path, first_frame):
    target = path + "[0]" if first_frame else path
    data = run_im([*im, target, "-alpha", "off", "-depth", "8", "rgb:-"])
    if not data or len(data) % 3 != 0:
        raise SystemExit(f"screenshots: bad decoded pixel data for {path}")
    pixels = len(data) // 3
    mean = sum(data) / (len(data) * 255.0)
    red = data[0::3]
    rmean = sum(red) / len(red)
    var = sum((v - rmean) ** 2 for v in red) / len(red)
    std = (var ** 0.5) / 255.0
    return pixels, mean, std


total = 0
ok = True
for name in ("main", "playlist", "idle", "audio"):
    path = os.path.join(out_dir, f"{name}.{ext}")
    if not os.path.isfile(path):
        raise SystemExit(f"screenshots: missing output {path}")
    size = os.path.getsize(path)
    pixels, mean, std = decode_stats(path, first_frame=False)
    width = 1280
    height = pixels // width
    good = pixels % width == 0 and height == 720 and mean > 0.002 and std > 0.01 and size > 1000
    ok = ok and good
    print(f"verified {name}.{ext}: {width}x{height} mean={mean:.4f} std={std:.4f} bytes={size} {'OK' if good else 'BAD'}")
    total += size

gif_path = os.path.join(out_dir, "demo.gif")
if not os.path.isfile(gif_path):
    raise SystemExit(f"screenshots: missing output {gif_path}")
gif_size = os.path.getsize(gif_path)
pixels, mean, std = decode_stats(gif_path, first_frame=True)
gif_w = 600
gif_h = pixels // gif_w
good = pixels % gif_w == 0 and 300 <= gif_h <= 380 and mean > 0.02 and std > 0.05 and gif_size > 5000
ok = ok and good
print(f"verified demo.gif: {gif_w}x{gif_h} mean={mean:.4f} std={std:.4f} bytes={gif_size} {'OK' if good else 'BAD'}")
total += gif_size

print(f"total screenshot bytes: {total} ({total / 1024:.1f} KiB, limit {max_total} bytes)")
if total > max_total:
    raise SystemExit(f"screenshots: total size {total} exceeds limit {max_total}")
if not ok:
    raise SystemExit("screenshots: verification failed (blank or wrong-size output)")
PY

say "screenshots: done"
