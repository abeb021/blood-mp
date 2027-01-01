#!/usr/bin/env bash
# shellcheck disable=SC2317,SC2329
# Generate real UI screenshots + demo GIF of blood-mp under a headless
# Xvfb + nested sway session (vo=wlshm, 1280x720).
#
# Outputs into docs/screenshots (or OUT_DIR):
#   main.<ext>      playing generated fixture with dual subtitles + controls
#   playlist.<ext>  three-item playlist panel open (Tab), keyboard selection
#   settings.<ext>  F2 settings → Subtitles sub-page, "Dual subtitles" row selected
#   study.<ext>     F4 dialogue search over the sidecar cues, query "signal"
#   tracks.<ext>    F3 tracks panel on the Subtitles tab with tracks listed
#   idle.<ext>      idle window (no inputs, force-window=yes)
#   audio.<ext>     audio-only compact card (generated m4a fixture)
#   demo.<ext>      dual subtitles on one frame (controls visible)
#   demo.gif        ~3.4 s animation: controls visible, auto-hide, wake on motion
# <ext> is webp when ImageMagick supports WebP, otherwise png.
#
# Default capture size is 1280x720 (docs/screenshots). Site assets use the
# site's 16:10 frames at 1600x1000: the controller already scales with the
# viewport, so keep UI_SCALE=1 and only bump the subtitle font size:
#   WIDTH=1600 HEIGHT=1000 SUB_FONT_SIZE=52 scripts/screenshots.sh
#
# Fixtures (a small MKV with two audio + two subtitle tracks, a 7-line sidecar
# SRT, a second video and an audio-only m4a) are generated with ffmpeg in a
# temporary directory; they are never committed. The player runs with private
# XDG directories and a temporary --config-dir so no user configuration or
# resume state is read or written.
#
# Usage:
#   scripts/screenshots.sh [path/to/blood-mp]
#   BIN=build/blood-mp OUT_DIR=docs/screenshots scripts/screenshots.sh
#
# Requires: Xvfb, sway, swaymsg, xdotool, python3, ffmpeg (with lavfi, aac,
# libx264 or mpeg4, matroska muxer and srt encoder) and ImageMagick.
#
# Nothing is written outside OUT_DIR and a temporary directory; the live
# desktop session is never touched.
set -euo pipefail
shopt -s nullglob

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BIN=${BIN:-${1:-$ROOT/build/blood-mp}}
OUT_DIR=${OUT_DIR:-$ROOT/docs/screenshots}

# Capture size and UI scale (overridable for 16:10 site assets, e.g.
# WIDTH=1600 HEIGHT=1000 SUB_FONT_SIZE=52; the responsive controller scale
# already follows the viewport, so UI_SCALE normally stays 1).
WIDTH=${WIDTH:-1280}
HEIGHT=${HEIGHT:-720}
UI_SCALE=${UI_SCALE:-1}
SUB_FONT_SIZE=${SUB_FONT_SIZE:-0}
CX=$((WIDTH / 2))
CY=$((HEIGHT / 2))
DEMO_SECONDS_MS=3400
DEMO_WAKE_MS=2400
DEMO_SLOT_MS=140
PIXDIFF="$ROOT/scripts/smoke/pixdiff.py"

PLAYER_CONFIG=""
PLAYER_CWD=""
SUB_OPTS=(--sub-pos=86 --secondary-sub-pos=8)
if [ "$SUB_FONT_SIZE" != "0" ]; then
  SUB_OPTS+=("--sub-font-size=$SUB_FONT_SIZE")
fi
# Play/pause button center from the controller layout (responsive viewport
# scale x UI scale, bar margin/padding, button size) so the study panel can be
# paused via mouse while its text field keeps SPACE as text input.
read -r PAUSE_X PAUSE_Y < <(awk -v w="$WIDTH" -v h="$HEIGHT" -v extra="$UI_SCALE" 'BEGIN {
  fit = w / 720.0; if (h / 720.0 < fit) fit = h / 720.0
  if (fit < 0.6) fit = 0.6; if (fit > 2.2) fit = 2.2
  guard = h / 96.0; if (w / 200.0 < guard) guard = w / 200.0
  u = (fit < guard ? fit : guard) * extra
  m = 16.0 * u; lim = (w < h ? w : h) * 0.06; if (lim < m) m = lim
  x = m + 10.0 * u + (34.0 * u) / 2.0
  y = h - m - 4.0 * u - (34.0 * u) / 2.0
  printf "%d %d\n", x, y
}')
MEDIA_MAIN=""
MEDIA_PLAYLIST=""
MEDIA_AUDIO=""
MEDIA_MAIN_REL="samples/harbor-signal.mkv"
MEDIA_PLAYLIST_REL="samples/night-shift.mkv"
MEDIA_AUDIO_REL="samples/blue-hour.m4a"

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
    for log in ffmpeg.log player.err player.out sway.log xvfb.log; do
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
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
# The player runs with cwd inside the temp dir for clean relative fixture paths.
BIN="$(cd -- "$(dirname -- "$BIN")" && pwd -P)/$(basename -- "$BIN")"

if [ ! -f "$PIXDIFF" ]; then
  printf 'screenshots: missing helper %s\n' "$PIXDIFF" >&2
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
for name in main playlist settings study tracks idle audio demo; do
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

# Move the pointer into the window with a small offset first: xdotool
# mousemove to the same coordinates as the previous section emits no motion
# event, leaving a freshly launched file player's controls hidden.
wake_pointer() {
  xdotool mousemove "$((CX - 24))" "$((CY - 24))"
  sleep 0.05
  xdotool mousemove "$CX" "$CY"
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
  (cd "$PLAYER_CWD" && exec "$BIN" --config-dir "$PLAYER_CONFIG" --vo=wlshm --ao=null "$@") \
    >"$TMP/player.out" 2>"$TMP/player.err" &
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

# Pause playback with the panel open, capture, toggle the panel closed and
# capture again; the same frozen video frame must differ only by the panel.
verify_panel_toggle() {
  local label="$1" key="$2" mode="$3"
  local open="$TMP/$label-verify-open.png" closed="$TMP/$label-verify-closed.png" out
  if [ "$mode" = "click" ]; then
    # Study search keeps the text section active, so SPACE types a space;
    # pause via the play/pause button on the bar instead.
    xdotool mousemove "$PAUSE_X" "$PAUSE_Y" click 1
  else
    xdotool key --clearmodifiers space
  fi
  sleep 0.35
  capture "$open"
  xdotool key --clearmodifiers "$key"
  sleep 0.35
  capture "$closed"
  out=$(python3 "$PIXDIFF" "$open" "$closed" --min-mae 0.002)
  say "verified $label panel open/close diff: $out"
}

# --- private Xvfb + nested sway session -----------------------------------
TMP=$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-screenshots.XXXXXX")
RUNTIME="$TMP/run"
PLAYER_CWD="$TMP"
mkdir -p "$RUNTIME" "$TMP/config" "$TMP/config-subs" "$TMP/demo-config" "$TMP/cache" "$TMP/state"
chmod 700 "$RUNTIME"

# --- generated fixtures (temp only) ---------------------------------------
MEDIA_DIR="$TMP/samples"
mkdir -p "$MEDIA_DIR"
MEDIA_MAIN="$MEDIA_DIR/harbor-signal.mkv"
MEDIA_PLAYLIST="$MEDIA_DIR/night-shift.mkv"
MEDIA_AUDIO="$MEDIA_DIR/blue-hour.m4a"

# English sidecar for the study panel (also embedded in the MKV as track 1).
cat >"$MEDIA_DIR/harbor-signal.srt" <<'EOF'
1
00:00:00,400 --> 00:00:02,900
The harbor lights are still on.

2
00:00:03,200 --> 00:00:05,800
We picked up a signal from the north station.

3
00:00:06,100 --> 00:00:08,700
Hold the line until the tide turns.

4
00:00:09,000 --> 00:00:11,600
The station clock is running slow again.

5
00:00:12,000 --> 00:00:14,400
Send the signal before the fog rolls in.

6
00:00:14,800 --> 00:00:17,200
Nobody leaves the harbor without a lantern.

7
00:00:17,600 --> 00:00:19,900
Wait for my signal at the east pier.
EOF

# French translation (embedded as the second subtitle track for dual subs).
cat >"$MEDIA_DIR/harbor-signal.fr.srt" <<'EOF'
1
00:00:00,400 --> 00:00:02,900
Les lumières du port sont encore allumées.

2
00:00:03,200 --> 00:00:05,800
Nous avons capté un signal de la station nord.

3
00:00:06,100 --> 00:00:08,700
Tiens la ligne jusqu'à ce que la marée tourne.

4
00:00:09,000 --> 00:00:11,600
L'horloge de la station retarde encore.

5
00:00:12,000 --> 00:00:14,400
Envoie le signal avant que le brouillard arrive.

6
00:00:14,800 --> 00:00:17,200
Personne ne quitte le port sans lanterne.

7
00:00:17,600 --> 00:00:19,900
Attends mon signal sur le quai est.
EOF

make_fixtures() {
  local -a venc=()
  local vsrc_main vsrc_playlist
  if ffmpeg -hide_banner -encoders 2>/dev/null | awk '$2 == "libx264" { found = 1 } END { exit(found ? 0 : 1) }'; then
    venc=(libx264 -preset veryfast -crf 28 -pix_fmt yuv420p -g 48)
  else
    venc=(mpeg4 -q:v 6 -pix_fmt yuv420p)
  fi
  # Dark animated gradients keep the screenshots calm and readable; fall back
  # to the classic test patterns on ffmpeg builds without the gradients filter.
  if ffmpeg -hide_banner -filters 2>/dev/null | grep -E '^[[:space:]]+\.S gradients[[:space:]]' >/dev/null; then
    vsrc_main="gradients=size=1280x720:rate=24:duration=20:c0=0x0b1118:c1=0x2a1218:c2=0x101a24:c3=0x161016:speed=0.008"
    vsrc_playlist="gradients=size=1280x720:rate=24:duration=20:c0=0x0a0f14:c1=0x10202c:c2=0x1a1626:c3=0x0d0d12:speed=0.01"
  else
    vsrc_main="testsrc2=size=1280x720:rate=24:duration=20"
    vsrc_playlist="smptebars=size=1280x720:rate=24:duration=20"
  fi

  # Main fixture: 720p animated background, two audio tracks (eng/fra) and two
  # subtitle tracks (English/French) so Tracks and dual subtitles are real.
  if ! ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "$vsrc_main" \
    -f lavfi -i "sine=frequency=440:sample_rate=48000:duration=20" \
    -f lavfi -i "sine=frequency=660:sample_rate=48000:duration=20" \
    -i "$MEDIA_DIR/harbor-signal.srt" -i "$MEDIA_DIR/harbor-signal.fr.srt" \
    -map 0:v -map 1:a -map 2:a -map 3:s -map 4:s \
    -c:v "${venc[@]}" -c:a aac -b:a 64k -c:s srt \
    -metadata title="Harbor Signal" \
    -metadata:s:a:0 language=eng -metadata:s:a:0 title="Stereo" \
    -metadata:s:a:1 language=fra -metadata:s:a:1 title="Commentary" \
    -metadata:s:s:0 language=eng -metadata:s:s:0 title="English" \
    -metadata:s:s:1 language=fra -metadata:s:s:1 title="Français" \
    -shortest "$MEDIA_MAIN" 2>"$TMP/ffmpeg.log"; then
    cat "$TMP/ffmpeg.log" >&2
    fail "could not generate $MEDIA_MAIN with ffmpeg"
  fi

  # Second playlist item: a second animated background with a different tone and title.
  if ! ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "$vsrc_playlist" \
    -f lavfi -i "sine=frequency=330:sample_rate=48000:duration=20" \
    -map 0:v -map 1:a -c:v "${venc[@]}" -c:a aac -b:a 64k \
    -metadata title="Night Shift" -shortest "$MEDIA_PLAYLIST" 2>"$TMP/ffmpeg.log"; then
    cat "$TMP/ffmpeg.log" >&2
    fail "could not generate $MEDIA_PLAYLIST with ffmpeg"
  fi

  # Audio-only fixture with metadata so the compact card shows a real title.
  if ! ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "sine=frequency=220:sample_rate=48000:duration=20" \
    -c:a aac -b:a 96k \
    -metadata title="Blue Hour" -metadata artist="Night Radio" \
    "$MEDIA_AUDIO" 2>"$TMP/ffmpeg.log"; then
    cat "$TMP/ffmpeg.log" >&2
    fail "could not generate $MEDIA_AUDIO with ffmpeg"
  fi
}
make_fixtures

# Private config dirs: freeze controls visible for stills, faster auto-hide
# for the demo animation. Never touches the user's config.
write_config() {
  local dir="$1" fade="$2" delay="$3" dual="$4"
  {
    printf 'ui-fade=%s\n' "$fade"
    printf 'ui-hide-delay=%s\n' "$delay"
    if [ "$UI_SCALE" != "1" ]; then
      printf 'ui-scale=%s\n' "$UI_SCALE"
    fi
    printf 'sub-background=yes\n'
    if [ "$dual" = "yes" ]; then
      printf 'sub-secondary=yes\n'
    fi
  } >"$dir/config.conf"
}
write_config "$TMP/config" 0.05 10 no
write_config "$TMP/config-subs" 0.05 10 yes
write_config "$TMP/demo-config" 0.18 1.2 yes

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
PLAYER_CONFIG="$TMP/config-subs"
start_player --loop-file=inf --force-window=yes --fullscreen=yes \
  --sub-auto=no "${SUB_OPTS[@]}" "$MEDIA_MAIN_REL"
if ! wait_window; then fail "main: window did not appear"; fi
sleep 0.8
wake_pointer
sleep 0.4
capture "$TMP/main.png"
save_shot main
stop_player

# --- playlist: three-item playlist panel, second row selected --------------
PLAYER_CONFIG="$TMP/config"
start_player --loop-file=inf --force-window=yes --fullscreen=yes --sub-auto=no \
  "$MEDIA_PLAYLIST_REL" "$MEDIA_MAIN_REL" "$MEDIA_AUDIO_REL"
if ! wait_window; then fail "playlist: window did not appear"; fi
sleep 0.6
# Visit each entry once with n/p so mpv resolves its metadata title before the
# playlist panel is opened (unvisited entries fall back to full paths).
xdotool key --clearmodifiers n
sleep 0.5
xdotool key --clearmodifiers n
sleep 0.5
xdotool key --clearmodifiers p
sleep 0.4
xdotool key --clearmodifiers p
sleep 0.6
wake_pointer
sleep 0.3
xdotool key --clearmodifiers Tab
sleep 0.4
xdotool key --clearmodifiers Down
sleep 0.35
capture "$TMP/playlist.png"
save_shot playlist
stop_player

# --- settings: F2 panel, navigate to the "Dual subtitles" row --------------
PLAYER_CONFIG="$TMP/config-subs"
start_player --loop-file=inf --force-window=yes --fullscreen=yes \
  --sub-auto=no "${SUB_OPTS[@]}" "$MEDIA_MAIN_REL"
if ! wait_window; then fail "settings: window did not appear"; fi
sleep 0.8
wake_pointer
sleep 0.3
xdotool key --clearmodifiers F2
sleep 0.4
# Settings root: Appearance -> Controls -> Subtitles, open Subtitles, then
# select "Dual subtitles" (row 3: size, background, dual subtitles, delay).
for key in Down Down Right Down Down; do
  xdotool key --clearmodifiers "$key"
  sleep 0.12
done
sleep 0.35
capture "$TMP/settings.png"
save_shot settings
verify_panel_toggle settings F2 key
stop_player

# --- tracks: F3 panel, Subtitles tab, English row highlighted --------------
PLAYER_CONFIG="$TMP/config-subs"
start_player --loop-file=inf --force-window=yes --fullscreen=yes \
  --sub-auto=no "${SUB_OPTS[@]}" "$MEDIA_MAIN_REL"
if ! wait_window; then fail "tracks: window did not appear"; fi
sleep 0.8
wake_pointer
sleep 0.3
xdotool key --clearmodifiers F3
sleep 0.4
xdotool key --clearmodifiers Right
sleep 0.3
xdotool key --clearmodifiers Down
sleep 0.35
capture "$TMP/tracks.png"
save_shot tracks
verify_panel_toggle tracks F3 key
stop_player

# --- study: F4 dialogue search over sidecar cues, query "signal" -----------
PLAYER_CONFIG="$TMP/config-subs"
start_player --loop-file=inf --force-window=yes --fullscreen=yes \
  --sub-auto=no "${SUB_OPTS[@]}" "$MEDIA_MAIN_REL"
if ! wait_window; then fail "study: window did not appear"; fi
sleep 0.8
wake_pointer
sleep 0.3
xdotool key --clearmodifiers F4
sleep 0.4
xdotool type --delay 80 "signal"
sleep 0.5
capture "$TMP/study.png"
save_shot study
verify_panel_toggle study F4 click
stop_player

# --- idle: no inputs --------------------------------------------------------
PLAYER_CONFIG="$TMP/config"
start_player --force-window=yes --fullscreen=yes
if ! wait_window; then fail "idle: window did not appear"; fi
sleep 0.6
wake_pointer
sleep 0.4
capture "$TMP/idle.png"
save_shot idle
stop_player

# --- audio-only: compact card (generated m4a) -------------------------------
PLAYER_CONFIG="$TMP/config"
start_player --loop-file=inf --force-window=yes --fullscreen=yes "$MEDIA_AUDIO_REL"
if ! wait_window; then fail "audio: window did not appear"; fi
sleep 0.8
wake_pointer
sleep 0.4
capture "$TMP/audio.png"
save_shot audio
stop_player

# --- demo still: dual subtitles on one frame -------------------------------
PLAYER_CONFIG="$TMP/config-subs"
start_player --loop-file=inf --force-window=yes --fullscreen=yes \
  --sub-auto=no "${SUB_OPTS[@]}" "$MEDIA_MAIN_REL"
if ! wait_window; then fail "demo: window did not appear"; fi
sleep 0.9
wake_pointer
sleep 0.4
capture "$TMP/demo.png"
save_shot demo
stop_player

# --- demo.gif: controls visible -> auto-hide -> wake on motion -------------
PLAYER_CONFIG="$TMP/demo-config"
DEMO_FRAMES="$TMP/demo-frames"
mkdir -p "$DEMO_FRAMES"
start_player --loop-file=inf --force-window=yes --fullscreen=yes \
  --sub-auto=no "${SUB_OPTS[@]}" "$MEDIA_MAIN_REL"
if ! wait_window; then fail "demo.gif: window did not appear"; fi
sleep 0.4
wake_pointer
sleep 0.25

DEMO_EXT="ppm"
if [ "$CAPTURE" = "ffmpeg" ]; then
  DEMO_EXT="png"
  WAKE_S=$(awk -v ms="$DEMO_WAKE_MS" 'BEGIN { printf "%.3f", ms / 1000 }')
  TOTAL_S=$(awk -v ms="$DEMO_SECONDS_MS" 'BEGIN { printf "%.3f", ms / 1000 }')
  ffmpeg -hide_banner -loglevel error -y -f x11grab -framerate 7 \
    -video_size "${WIDTH}x${HEIGHT}" -i "$DISPLAY" -t "$TOTAL_S" \
    "$DEMO_FRAMES/frame-%04d.png" &
  FF_PID=$!
  sleep "$WAKE_S"
  xdotool mousemove $((CX + 10)) $((CY + 10))
  if ! wait "$FF_PID"; then
    fail "demo.gif: ffmpeg x11grab recording failed"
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
python3 - "$OUT_DIR" "$EXT" "$WIDTH" "$HEIGHT" "${IM[@]}" <<'PY'
import os
import sys

out_dir, ext = sys.argv[1], sys.argv[2]
want_w, want_h = int(sys.argv[3]), int(sys.argv[4])
im = sys.argv[5:]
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
for name in ("main", "playlist", "settings", "study", "tracks", "idle", "audio", "demo"):
    path = os.path.join(out_dir, f"{name}.{ext}")
    if not os.path.isfile(path):
        raise SystemExit(f"screenshots: missing output {path}")
    size = os.path.getsize(path)
    pixels, mean, std = decode_stats(path, first_frame=False)
    width = want_w
    height = pixels // width
    good = pixels % width == 0 and height == want_h and mean > 0.002 and std > 0.01 and size > 1000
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
good = pixels % gif_w == 0 and 300 <= gif_h <= 400 and mean > 0.02 and std > 0.05 and gif_size > 5000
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
