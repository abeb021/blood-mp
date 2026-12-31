#!/usr/bin/env bash
# Headless real-video playback benchmark on the Wayland/GPU path:
# blood-mp vs system mpv inside an isolated headless Weston session.
#
# Starts `weston --backend=headless --renderer=gl --width=1920 --height=1080
# --refresh-rate=60000 --no-config --socket=wayland-test --idle-time=0` in a
# private runtime/home/state directory (live WAYLAND_DISPLAY, DISPLAY, D-Bus
# and XDG session variables are removed), then runs both players with
# `--no-config --vo=gpu-next --hwdec=auto-safe --ao=null --mute=yes
# --force-window=yes --framedrop=no` on a real 1920x1080 60 fps H.264/AAC clip.
# Measures startup to the first displayed frame, idle and playback PSS/RSS,
# playback CPU on one core, dropped frames, estimated FPS, threads and process
# count. Linux only (reads /proc); prints a markdown table.
#
# `--framedrop=no` is intentional: it avoids false frame drops under headless
# Weston. blood-mp uses its Linux default `gpu-api=opengl`; mpv's default
# `gpu-api=auto` picks Vulkan on hosts where it is available. Pass the same
# `BENCH_WL_EXTRA` to both binaries to compare explicit APIs.
#
# Usage:
#   scripts/bench-video-wayland.sh
#   BENCH_VIDEO=/path/to/1080p60.mp4 scripts/bench-video-wayland.sh
#   BENCH_WESTON=/path/to/weston scripts/bench-video-wayland.sh
#   nix shell nixpkgs#weston --command scripts/bench-video-wayland.sh
#
# Environment overrides:
#   BIN                 blood-mp binary (default: <repo>/build/blood-mp)
#   MPV_BIN             reference mpv binary (default: mpv from PATH)
#   BENCH_WESTON        weston binary (default: weston from PATH)
#   BENCH_VIDEO         real 1080p60 H.264/AAC clip (default: a deterministic
#                       12 s fixture generated with ffmpeg into a temp dir)
#   BENCH_RUNS          alternating runs per binary (default 3)
#   BENCH_PLAY_SECONDS  seconds of video to play per run (default 10)
#   BENCH_IDLE_SECONDS  idle CPU/memory window per run (default 10)
#   BENCH_HWDEC         hwdec mode passed to both binaries (default auto-safe)
#   BENCH_WL_VO         video output passed to both binaries (default gpu-next)
#   BENCH_WL_EXTRA      extra shell-like arguments passed to both binaries
#                       (e.g. BENCH_WL_EXTRA='--gpu-api=opengl')
#   BENCH_MAX_STARTUP_MS     optional guardrail: fail if blood-mp median startup exceeds this
#   BENCH_MAX_IDLE_PSS_MB    optional guardrail: fail if blood-mp median idle PSS exceeds this
#   BENCH_MAX_PLAY_PSS_MB    optional guardrail: fail if blood-mp median playing PSS exceeds this
#   BENCH_MAX_PLAY_CPU       optional guardrail: fail if blood-mp median playing CPU exceeds this
#
# Guardrails are unset by default; the table and measurements are always produced first,
# then any exceeded limit makes the script exit nonzero. Measurement semantics never change.
#
# Requirements: Linux (/proc), python3, weston with headless GL renderer support,
# and ffmpeg/ffprobe for the default fixture and metadata. Xvfb is not needed.
# Weston and the temporary directory are always cleaned up on exit or failure.
set -euo pipefail

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

BIN_ARG=${BIN:-$ROOT/build/blood-mp}
MPV_ARG=${MPV_BIN:-mpv}
WESTON_ARG=${BENCH_WESTON:-}
RUNS=${BENCH_RUNS:-3}
PLAY_SECONDS=${BENCH_PLAY_SECONDS:-10}
IDLE_SECONDS=${BENCH_IDLE_SECONDS:-10}
HWDEC=${BENCH_HWDEC:-auto-safe}
MAX_STARTUP_MS=${BENCH_MAX_STARTUP_MS:-}
MAX_IDLE_PSS_MB=${BENCH_MAX_IDLE_PSS_MB:-}
MAX_PLAY_PSS_MB=${BENCH_MAX_PLAY_PSS_MB:-}
MAX_PLAY_CPU=${BENCH_MAX_PLAY_CPU:-}

BIN_PATH=$(command -v "$BIN_ARG" 2>/dev/null || true)
if [ -z "$BIN_PATH" ]; then
  printf 'bench-video-wayland: blood-mp binary not found/executable: %s\n' "$BIN_ARG" >&2
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
MPV_PATH=$(command -v "$MPV_ARG" 2>/dev/null || true)
if [ -z "$MPV_PATH" ]; then
  printf 'bench-video-wayland: reference mpv binary not found/executable: %s\n' "$MPV_ARG" >&2
  printf 'Install mpv or set MPV_BIN=/path/to/mpv\n' >&2
  exit 2
fi
if [ -n "$WESTON_ARG" ]; then
  if [ -x "$WESTON_ARG" ]; then
    WESTON_PATH=$WESTON_ARG
  else
    WESTON_PATH=$(command -v "$WESTON_ARG" 2>/dev/null || true)
  fi
else
  WESTON_PATH=$(command -v weston 2>/dev/null || true)
fi
if [ -z "$WESTON_PATH" ] || [ ! -x "$WESTON_PATH" ]; then
  printf 'bench-video-wayland: weston not found (set BENCH_WESTON=/path/to/weston or install weston)\n' >&2
  printf 'Try: nix shell nixpkgs#weston --command scripts/bench-video-wayland.sh\n' >&2
  printf "Or:  nix build nixpkgs#weston && BENCH_WESTON=\$PWD/result/bin/weston scripts/bench-video-wayland.sh\n" >&2
  exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
  printf 'bench-video-wayland: python3 is required\n' >&2
  exit 2
fi
if [ ! -r /proc/self/stat ] || [ ! -r /proc/self/smaps_rollup ]; then
  printf 'bench-video-wayland: requires Linux /proc (stat and smaps_rollup)\n' >&2
  exit 2
fi
if [ -z "${BENCH_VIDEO:-}" ] && ! command -v ffmpeg >/dev/null 2>&1; then
  printf 'bench-video-wayland: BENCH_VIDEO is unset and ffmpeg is not available to generate the fixture\n' >&2
  exit 2
fi

printf 'bench-video-wayland: blood-mp=%s\n' "$BIN_PATH" >&2
printf 'bench-video-wayland: mpv=%s\n' "$MPV_PATH" >&2
printf 'bench-video-wayland: weston=%s\n' "$WESTON_PATH" >&2

exec python3 - "$BIN_PATH" "$MPV_PATH" "$WESTON_PATH" "$RUNS" "$PLAY_SECONDS" "$IDLE_SECONDS" "$HWDEC" \
  "${BENCH_VIDEO:-}" "$MAX_STARTUP_MS" "$MAX_IDLE_PSS_MB" "$MAX_PLAY_PSS_MB" "$MAX_PLAY_CPU" <<'PY'
from __future__ import annotations

import json
import math
import os
import shlex
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

CLK = os.sysconf("SC_CLK_TCK")
STAT_MSG = ("STAT ${time-pos} ${frame-drop-count} ${decoder-frame-drop-count} "
            "${estimated-vf-fps} ${mistimed-frame-count} ${vo-delayed-frame-count}")


def fail(msg: str) -> None:
    sys.exit(f"bench-video-wayland: {msg}")


def stop_process(proc: subprocess.Popen | None) -> None:
    if proc is None:
        return
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()


def stop_weston(proc: subprocess.Popen[bytes] | None) -> None:
    # Weston is started in its own session so its helper children
    # (weston-keyboard, weston-desktop-shell) are cleaned up with it.
    if proc is None:
        return
    pgid = proc.pid
    if proc.poll() is None:
        try:
            os.killpg(pgid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(pgid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            proc.wait()
    else:
        try:
            os.killpg(pgid, signal.SIGTERM)
        except ProcessLookupError:
            pass


def make_fixture(path: Path) -> None:
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        fail("BENCH_VIDEO is unset and ffmpeg is not available to generate the fixture")
    cmd = [
        ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
        "-f", "lavfi", "-i", "testsrc2=size=1920x1080:rate=60:duration=12",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=12",
        "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k", "-shortest", str(path),
    ]
    res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        fail(f"ffmpeg fixture generation failed: {res.stderr.strip()[-400:]}")


def start_weston(work: Path, weston: str, renderer: str = "gl",
                 width: int = 1920, height: int = 1080,
                 refresh: str = "60000") -> tuple[subprocess.Popen[bytes], Path, str]:
    runtime = work / "runtime"
    home = work / "weston-home"
    xdg = work / "weston-xdg"
    for directory in (runtime, home, xdg):
        directory.mkdir(parents=True, exist_ok=True)
    os.chmod(runtime, 0o700)
    env = {k: v for k, v in os.environ.items() if k not in (
        "WAYLAND_DISPLAY", "DISPLAY", "SWAYSOCK", "DBUS_SESSION_BUS_ADDRESS",
        "XDG_RUNTIME_DIR", "XDG_CONFIG_HOME", "XDG_STATE_HOME",
        "XDG_CACHE_HOME", "XDG_DATA_HOME")}
    env.update({
        "XDG_RUNTIME_DIR": str(runtime),
        "XDG_CONFIG_HOME": str(xdg),
        "HOME": str(home),
    })
    log_path = work / "weston.log"
    log = open(log_path, "wb")
    try:
        proc = subprocess.Popen([
            weston, "--backend=headless", f"--renderer={renderer}",
            f"--width={width}", f"--height={height}", "--no-config",
            f"--refresh-rate={refresh}",
            "--socket=wayland-test", "--idle-time=0", f"--log={log_path}",
        ], env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    except OSError as exc:
        log.close()
        fail(f"failed to start weston ({weston}): {exc}")
    log.close()

    def log_tail() -> str:
        try:
            return log_path.read_text(errors="replace")[-800:]
        except OSError:
            return ""

    try:
        deadline = time.monotonic() + 10.0
        while time.monotonic() < deadline:
            if proc.poll() is not None:
                raise RuntimeError(
                    f"weston exited with code {proc.returncode}: {log_tail()}")
            if (runtime / "wayland-test").exists():
                try:
                    text = log_path.read_text(errors="replace")
                except OSError:
                    text = ""
                if "Output 'headless' enabled" in text:
                    return proc, runtime, "wayland-test"
            time.sleep(0.05)
        raise RuntimeError(f"weston did not become ready: {log_tail()}")
    except BaseException:
        stop_weston(proc)
        raise


def base_env(work: Path, runtime: Path, socket: str) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items() if k not in (
        "WAYLAND_DISPLAY", "DISPLAY", "SWAYSOCK", "DBUS_SESSION_BUS_ADDRESS",
        "XDG_RUNTIME_DIR", "XDG_STATE_HOME", "XDG_CONFIG_HOME")}
    state = work / "state"
    env.update({
        "WAYLAND_DISPLAY": socket,
        "XDG_RUNTIME_DIR": str(runtime),
        "XDG_STATE_HOME": str(state),
    })
    return env


def reset_state(work: Path) -> None:
    state = work / "state"
    shutil.rmtree(state, ignore_errors=True)
    state.mkdir(parents=True, exist_ok=True)


def proc_ticks(pid: int) -> int:
    text = Path(f"/proc/{pid}/stat").read_text()
    fields = text[text.rfind(")") + 2:].split()
    return int(fields[11]) + int(fields[12])


def proc_status(pid: int) -> dict[str, str]:
    out: dict[str, str] = {}
    for line in Path(f"/proc/{pid}/status").read_text().splitlines():
        key, _, val = line.partition(":")
        out[key] = val.strip()
    return out


def proc_pss_mb(pid: int) -> float | None:
    try:
        for line in Path(f"/proc/{pid}/smaps_rollup").read_text().splitlines():
            if line.startswith("Pss:"):
                return int(line.split()[1]) / 1024.0
    except (FileNotFoundError, ProcessLookupError):
        return None
    return None


def proc_rss_mb(pid: int) -> float | None:
    try:
        status = proc_status(pid)
        if "VmRSS" in status:
            return int(status["VmRSS"].split()[0]) / 1024.0
    except (FileNotFoundError, ProcessLookupError):
        return None
    return None


def child_count(pid: int) -> int:
    count = 0
    try:
        for task in os.listdir(f"/proc/{pid}/task"):
            text = Path(f"/proc/{pid}/task/{task}/children").read_text().strip()
            if text:
                count += len(text.split())
    except (FileNotFoundError, ProcessLookupError, PermissionError):
        pass
    return count


def common_args(vo: str, hwdec: str) -> list[str]:
    args = ["--no-config"]
    if vo:
        args.append(f"--vo={vo}")
    args += [
        f"--hwdec={hwdec}", "--ao=null", "--mute=yes", "--force-window=yes",
        "--framedrop=no",
    ]
    extra = os.environ.get("BENCH_WL_EXTRA", "").strip()
    if extra:
        args.extend(shlex.split(extra))
    return args


def version_line(binary: str, flag: str) -> str:
    try:
        res = subprocess.run([binary, flag], stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    for line in res.stdout.splitlines():
        if line.strip():
            return line.strip()
    return "unknown"


def measure_startup(binary: str, video: str, work: Path, env: dict[str, str],
                    vo: str, hwdec: str) -> float:
    reset_state(work)
    argv = [binary, *common_args(vo, hwdec), "--length=0.4", "--terminal=yes",
            "--msg-level=all=no,cplayer=v", video]
    lines: list[str] = []
    first_ms: float | None = None
    t0 = time.perf_counter_ns()
    try:
        proc = subprocess.Popen(argv, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, bufsize=1)
    except OSError as exc:
        fail(f"failed to start {binary}: {exc}")

    def reader() -> None:
        nonlocal first_ms
        assert proc.stdout is not None
        for line in proc.stdout:
            now_ms = (time.perf_counter_ns() - t0) / 1e6
            lines.append(line.rstrip())
            if "first video frame after restart shown" in line:
                first_ms = now_ms

    thread = threading.Thread(target=reader, daemon=True)
    thread.start()
    try:
        try:
            proc.wait(timeout=20)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            fail(f"startup run for {binary} timed out")
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
    thread.join(timeout=1)
    if proc.returncode != 0:
        fail(f"startup run for {binary} exited with code {proc.returncode}: "
             + " | ".join(lines[-4:]))
    if first_ms is None:
        fail(f"startup run for {binary} never reported the first video frame")
    return first_ms


def parse_stat_line(line: str) -> dict[str, float]:
    parts = line.split()
    vals: list[float] = []
    for index in range(1, 5):
        try:
            vals.append(float(parts[index]))
        except (IndexError, ValueError):
            vals.append(0.0)
    return {"vo_drop": vals[1], "dec_drop": vals[2], "vf_fps": vals[3]}


def measure_playback(binary: str, video: str, work: Path, env: dict[str, str],
                     vo: str, hwdec: str, length: float) -> dict:
    reset_state(work)
    argv = [binary, *common_args(vo, hwdec), f"--length={length:g}",
            "--terminal=yes", f"--term-status-msg={STAT_MSG}", video]
    try:
        proc = subprocess.Popen(argv, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, bufsize=1)
    except OSError as exc:
        fail(f"failed to start {binary}: {exc}")
    lines: list[str] = []
    decoder = "unknown"
    vo_line = ""

    def reader() -> None:
        nonlocal decoder, vo_line
        assert proc.stdout is not None
        for line in proc.stdout:
            stripped = line.rstrip()
            lines.append(stripped)
            if "Using hardware decoding (" in line:
                decoder = line.split("Using hardware decoding (", 1)[1].split(")", 1)[0]
            if line.startswith("VO: ["):
                vo_line = line.strip()

    thread = threading.Thread(target=reader, daemon=True)
    thread.start()
    pss_samples: list[float] = []
    rss_samples: list[float] = []
    threads = 0
    procs = 1
    cpu_pct: float | None = None
    try:
        time.sleep(1.0)
        if proc.poll() is not None:
            thread.join(timeout=1)
            fail(f"playback run for {binary} exited before steady playback "
                 f"(exit {proc.returncode})")
        c0 = proc_ticks(proc.pid)
        w0 = time.perf_counter()
        sample_end = min(time.monotonic() + max(1.0, length - 2.5), w0 + 5.0)
        while time.monotonic() < sample_end and proc.poll() is None:
            pss = proc_pss_mb(proc.pid)
            rss = proc_rss_mb(proc.pid)
            if pss is not None:
                pss_samples.append(pss)
            if rss is not None:
                rss_samples.append(rss)
            try:
                status = proc_status(proc.pid)
                threads = max(threads, int(status.get("Threads", 0)))
                procs = max(procs, 1 + child_count(proc.pid))
            except (FileNotFoundError, ProcessLookupError):
                break
            time.sleep(0.1)
        if proc.poll() is None:
            c1 = proc_ticks(proc.pid)
            w1 = time.perf_counter()
            if w1 > w0:
                cpu_pct = ((c1 - c0) / CLK) / (w1 - w0) * 100.0
        try:
            proc.wait(timeout=length + 10)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            fail(f"playback run for {binary} timed out")
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
    thread.join(timeout=1)
    if proc.returncode != 0:
        fail(f"playback run for {binary} exited with code {proc.returncode}: "
             + " | ".join(lines[-4:]))
    stats = [parse_stat_line(line) for line in lines if line.startswith("STAT ")]
    vo_drop = max((s["vo_drop"] for s in stats), default=0.0)
    dec_drop = max((s["dec_drop"] for s in stats), default=0.0)
    fps_values = [s["vf_fps"] for s in stats if s["vf_fps"] > 0]
    if not pss_samples or not rss_samples or cpu_pct is None:
        fail(f"playback sampling for {binary} did not collect enough data")
    return {
        "decoder": decoder,
        "vo_line": vo_line,
        "vo_drop": vo_drop,
        "dec_drop": dec_drop,
        "fps": statistics.median(fps_values) if fps_values else None,
        "pss_median": statistics.median(pss_samples),
        "pss_max": max(pss_samples),
        "rss_median": statistics.median(rss_samples),
        "cpu_pct": cpu_pct,
        "threads": threads,
        "procs": procs,
    }


def measure_idle(binary: str, work: Path, env: dict[str, str],
                 vo: str, hwdec: str, seconds: float) -> dict:
    reset_state(work)
    argv = [binary, *common_args(vo, hwdec), "--idle=yes", "--terminal=no"]
    try:
        proc = subprocess.Popen(argv, env=env, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL)
    except OSError as exc:
        fail(f"failed to start {binary}: {exc}")
    pss_samples: list[float] = []
    rss_samples: list[float] = []
    threads = 0
    procs = 1
    cpu_pct: float | None = None
    try:
        time.sleep(2.5)
        if proc.poll() is not None:
            fail(f"idle run for {binary} exited early with code {proc.returncode}")
        c0 = proc_ticks(proc.pid)
        w0 = time.perf_counter()
        while time.perf_counter() - w0 < seconds:
            pss = proc_pss_mb(proc.pid)
            rss = proc_rss_mb(proc.pid)
            if pss is not None:
                pss_samples.append(pss)
            if rss is not None:
                rss_samples.append(rss)
            time.sleep(0.2)
        c1 = proc_ticks(proc.pid)
        w1 = time.perf_counter()
        status = proc_status(proc.pid)
        threads = int(status.get("Threads", 0))
        procs = 1 + child_count(proc.pid)
        if w1 > w0:
            cpu_pct = ((c1 - c0) / CLK) / (w1 - w0) * 100.0
    finally:
        stop_process(proc)
    if not pss_samples or not rss_samples or cpu_pct is None:
        fail(f"idle sampling for {binary} did not collect enough data")
    return {
        "pss_median": statistics.median(pss_samples),
        "pss_max": max(pss_samples),
        "rss_median": statistics.median(rss_samples),
        "rss_max": max(rss_samples),
        "cpu_pct": cpu_pct,
        "threads": threads,
        "procs": procs,
    }


def parse_limit(name: str, raw: str) -> float | None:
    if not raw:
        return None
    try:
        value = float(raw)
    except ValueError:
        fail(f"{name} must be a positive number (got {raw!r})")
    if not math.isfinite(value) or value <= 0:
        fail(f"{name} must be a positive number (got {raw!r})")
    return value


def handle_signal(signum: int, _frame: object) -> None:
    raise SystemExit(128 + signum)


def main() -> None:
    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, handle_signal)

    (bin_path, mpv_path, weston_path, runs_s, play_s, idle_s, hwdec, video_arg,
     max_startup_s, max_idle_pss_s, max_play_pss_s, max_play_cpu_s) = sys.argv[1:13]
    try:
        runs = int(runs_s)
        play_seconds = float(play_s)
        idle_seconds = float(idle_s)
    except ValueError:
        fail(f"invalid numeric setting: BENCH_RUNS={runs_s!r} "
             f"BENCH_PLAY_SECONDS={play_s!r} BENCH_IDLE_SECONDS={idle_s!r}")
    if (not math.isfinite(play_seconds) or not math.isfinite(idle_seconds)
            or runs < 1 or play_seconds < 3 or idle_seconds < 1):
        fail("BENCH_RUNS must be >= 1, BENCH_PLAY_SECONDS >= 3 and BENCH_IDLE_SECONDS >= 1")
    max_startup = parse_limit("BENCH_MAX_STARTUP_MS", max_startup_s)
    max_idle_pss = parse_limit("BENCH_MAX_IDLE_PSS_MB", max_idle_pss_s)
    max_play_pss = parse_limit("BENCH_MAX_PLAY_PSS_MB", max_play_pss_s)
    max_play_cpu = parse_limit("BENCH_MAX_PLAY_CPU", max_play_cpu_s)
    vo = os.environ.get("BENCH_WL_VO", "gpu-next").strip() or "gpu-next"
    extra = os.environ.get("BENCH_WL_EXTRA", "").strip()
    if extra:
        try:
            shlex.split(extra)
        except ValueError as exc:
            fail(f"BENCH_WL_EXTRA is not a valid argument list: {exc}")
    hwdec = hwdec.strip() or "auto-safe"

    print(f"bench-video-wayland: blood-mp version: {version_line(bin_path, '--version')}",
          file=sys.stderr)
    print(f"bench-video-wayland: mpv version: {version_line(mpv_path, '--version')}",
          file=sys.stderr)

    with tempfile.TemporaryDirectory(prefix="blood-mp-bench-wl-") as td:
        work = Path(td)
        video = Path(video_arg) if video_arg else work / "fixture-1080p60.mp4"
        if not video_arg:
            make_fixture(video)
        if not video.is_file():
            fail(f"BENCH_VIDEO not found: {video}")
        ffprobe = shutil.which("ffprobe")
        if ffprobe:
            try:
                probe = subprocess.run(
                    [ffprobe, "-v", "error", "-select_streams", "v:0", "-show_entries",
                     "stream=codec_name,width,height,r_frame_rate", "-show_entries",
                     "format=duration,size", "-of", "json", str(video)],
                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                    timeout=15)
                info = json.loads(probe.stdout) if probe.returncode == 0 else {}
            except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError):
                info = {}
            stream = (info.get("streams") or [{}])[0]
            fmt = info.get("format") or {}
            print(f"bench-video-wayland: fixture={video}", file=sys.stderr)
            print(f"bench-video-wayland: video={stream.get('codec_name', '?')} "
                  f"{stream.get('width', '?')}x{stream.get('height', '?')}"
                  f"@{stream.get('r_frame_rate', '?')} "
                  f"duration={float(fmt.get('duration', 0.0)):.2f}s "
                  f"size={int(fmt.get('size', 0)) / 1e6:.1f}MB", file=sys.stderr)
        else:
            print(f"bench-video-wayland: fixture={video} (ffprobe not available)",
                  file=sys.stderr)

        binaries = [("blood-mp", bin_path), ("mpv", mpv_path)]
        samples: dict[str, dict[str, list]] = {
            name: {"startup": [], "play": [], "idle": []} for name, _ in binaries
        }
        weston_proc: subprocess.Popen[bytes] | None = None
        weston_pss: float | None = None
        weston_rss: float | None = None
        try:
            try:
                weston_proc, runtime, socket = start_weston(work, weston_path)
            except RuntimeError as exc:
                fail(str(exc))
            env = base_env(work, runtime, socket)
            print(f"bench-video-wayland: weston renderer=gl width=1920 height=1080 "
                  f"refresh=60000 socket={socket} runtime={runtime}", file=sys.stderr)
            for run in range(runs):
                order = binaries if run % 2 == 0 else list(reversed(binaries))
                for name, binary in order:
                    reset_state(work)
                    startup = measure_startup(binary, str(video), work, env, vo, hwdec)
                    play = measure_playback(binary, str(video), work, env, vo, hwdec,
                                            play_seconds)
                    idle = measure_idle(binary, work, env, vo, hwdec, idle_seconds)
                    samples[name]["startup"].append(startup)
                    samples[name]["play"].append(play)
                    samples[name]["idle"].append(idle)
                    if run == 0:
                        print(f"bench-video-wayland: {name} decoder={play['decoder']} "
                              f"vo={play['vo_line'] or 'unknown'}", file=sys.stderr)
            weston_pss = proc_pss_mb(weston_proc.pid)
            weston_rss = proc_rss_mb(weston_proc.pid)
        finally:
            stop_weston(weston_proc)

        rows: dict[str, dict] = {}
        for name, _ in binaries:
            s = samples[name]
            plays = s["play"]
            idles = s["idle"]
            fps_values = [x["fps"] for x in plays if x["fps"] is not None]
            rows[name] = {
                "startup": statistics.median(s["startup"]),
                "idle_pss": statistics.median(x["pss_median"] for x in idles),
                "idle_rss": statistics.median(x["rss_median"] for x in idles),
                "idle_cpu": statistics.median(x["cpu_pct"] for x in idles),
                "play_pss": statistics.median(x["pss_median"] for x in plays),
                "play_pss_max": max(x["pss_max"] for x in plays),
                "play_rss": statistics.median(x["rss_median"] for x in plays),
                "play_cpu": statistics.median(x["cpu_pct"] for x in plays),
                "vo_drop": max(x["vo_drop"] for x in plays),
                "dec_drop": max(x["dec_drop"] for x in plays),
                "fps": statistics.median(fps_values) if fps_values else None,
                "threads_idle": statistics.median(x["threads"] for x in idles),
                "threads_play": statistics.median(x["threads"] for x in plays),
                "procs": max(x["procs"] for x in plays),
                "decoder": plays[0]["decoder"],
            }

        print(f"bench-video-wayland: runs={runs} play={play_seconds:g}s "
              f"idle={idle_seconds:g}s vo={vo} hwdec={hwdec} "
              f"extra={extra or '-'}", file=sys.stderr)
        if weston_pss is not None and weston_rss is not None:
            print(f"bench-video-wayland: weston idle pss={weston_pss:.1f}MB "
                  f"rss={weston_rss:.1f}MB", file=sys.stderr)
        else:
            print("bench-video-wayland: weston idle pss/rss unavailable", file=sys.stderr)

        print()
        print("| Metric | blood-mp | mpv |")
        print("|---|---:|---:|")

        def line(label: str, key: str, fmt: str) -> None:
            cells = []
            for name, _ in binaries:
                value = rows[name][key]
                cells.append("n/a" if value is None else fmt.format(value))
            print(f"| {label} | " + " | ".join(cells) + " |")

        line("Startup to first frame (ms)", "startup", "{:.1f}")
        line("Idle PSS (MB)", "idle_pss", "{:.1f}")
        line("Idle RSS (MB)", "idle_rss", "{:.1f}")
        line("Idle CPU (one core, %)", "idle_cpu", "{:.2f}")
        line("Playing PSS (MB, median)", "play_pss", "{:.1f}")
        line("Playing PSS (MB, peak)", "play_pss_max", "{:.1f}")
        line("Playing RSS (MB, median)", "play_rss", "{:.1f}")
        line("Playing CPU (one core, %)", "play_cpu", "{:.1f}")
        line("Video frames dropped", "vo_drop", "{:.0f}")
        line("Decoder frames dropped", "dec_drop", "{:.0f}")
        line("Estimated video FPS", "fps", "{:.1f}")
        line("Threads idle", "threads_idle", "{:.0f}")
        line("Threads playing", "threads_play", "{:.0f}")
        line("Processes", "procs", "{:.0f}")
        print()

        blood = rows["blood-mp"]
        limits = (
            ("startup to first frame", "startup", max_startup, "BENCH_MAX_STARTUP_MS", "ms"),
            ("idle PSS (median)", "idle_pss", max_idle_pss, "BENCH_MAX_IDLE_PSS_MB", "MB"),
            ("playing PSS (median)", "play_pss", max_play_pss, "BENCH_MAX_PLAY_PSS_MB", "MB"),
            ("playing CPU (one core)", "play_cpu", max_play_cpu, "BENCH_MAX_PLAY_CPU", "%"),
        )
        exceeded = False
        for label, key, limit, env_name, unit in limits:
            if limit is None:
                continue
            actual = blood[key]
            if actual > limit:
                exceeded = True
                print(f"bench-video-wayland: guardrail FAIL {env_name}: {label} "
                      f"{actual:.1f} {unit} > {limit:g} {unit}", file=sys.stderr)
            else:
                print(f"bench-video-wayland: guardrail OK {env_name}: {label} "
                      f"{actual:.1f} {unit} <= {limit:g} {unit}", file=sys.stderr)
        if exceeded:
            sys.exit("bench-video-wayland: guardrail check failed")


if __name__ == "__main__":
    main()
PY
