#!/usr/bin/env bash
# Headless real-video playback benchmark: blood-mp vs system mpv.
#
# Runs both binaries on a real 1920x1080 60 fps H.264/AAC clip inside an
# isolated Xvfb display (X11 software video output, no compositor or audio
# device in use). Measures startup to the first displayed video frame, idle and
# playback PSS/RSS, playback CPU on one core, dropped frames, threads and
# process count. Linux only (reads /proc); prints a markdown table.
#
# Usage:
#   scripts/bench-video.sh
#   BIN=build/blood-mp BENCH_VIDEO=/path/to/1080p60.mp4 scripts/bench-video.sh
#
# Environment overrides:
#   BIN                 blood-mp binary (default: <repo>/build/blood-mp)
#   MPV_BIN             reference mpv binary (default: mpv from PATH)
#   BENCH_VIDEO         real 1080p60 H.264/AAC clip (default: a deterministic
#                       12 s fixture generated with ffmpeg into a temp dir)
#   BENCH_RUNS          alternating runs per binary (default 3)
#   BENCH_PLAY_SECONDS  seconds of video to play per run (default 10)
#   BENCH_IDLE_SECONDS  idle CPU/memory window per run (default 10)
#   BENCH_HWDEC         hwdec mode passed to both binaries (default auto-safe)
#   BENCH_MAX_STARTUP_MS     optional guardrail: fail if blood-mp median startup exceeds this
#   BENCH_MAX_IDLE_PSS_MB    optional guardrail: fail if blood-mp median idle PSS exceeds this
#   BENCH_MAX_PLAY_PSS_MB    optional guardrail: fail if blood-mp median playing PSS exceeds this
#   BENCH_MAX_PLAY_CPU       optional guardrail: fail if blood-mp median playing CPU exceeds this
#
# Guardrails are unset by default; the table and measurements are always produced first,
# then any exceeded limit makes the script exit nonzero. Measurement semantics never change.
#
# Each run uses a fresh private XDG_STATE_HOME and XDG_RUNTIME_DIR so resume
# state, config files and D-Bus/MPRIS from the live session never interfere.
set -euo pipefail

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

BIN_ARG=${BIN:-$ROOT/build/blood-mp}
MPV_ARG=${MPV_BIN:-mpv}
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
  printf 'bench-video: blood-mp binary not found/executable: %s\n' "$BIN_ARG" >&2
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
MPV_PATH=$(command -v "$MPV_ARG" 2>/dev/null || true)
if [ -z "$MPV_PATH" ]; then
  printf 'bench-video: reference mpv binary not found/executable: %s\n' "$MPV_ARG" >&2
  printf 'Install mpv or set MPV_BIN=/path/to/mpv\n' >&2
  exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
  printf 'bench-video: python3 is required\n' >&2
  exit 2
fi
if ! command -v Xvfb >/dev/null 2>&1; then
  printf 'bench-video: Xvfb is required for the headless video output\n' >&2
  exit 2
fi

printf 'bench-video: blood-mp=%s\n' "$BIN_PATH" >&2
printf 'bench-video: mpv=%s\n' "$MPV_PATH" >&2

python3 - "$BIN_PATH" "$MPV_PATH" "$RUNS" "$PLAY_SECONDS" "$IDLE_SECONDS" "$HWDEC" "${BENCH_VIDEO:-}" \
  "$MAX_STARTUP_MS" "$MAX_IDLE_PSS_MB" "$MAX_PLAY_PSS_MB" "$MAX_PLAY_CPU" <<'PY'
from __future__ import annotations

import json
import math
import os
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

CLK = os.sysconf("SC_CLK_TCK")
STAT_MSG = ("STAT ${time-pos} ${frame-drop-count} ${decoder-frame-drop-count} "
            "${estimated-vf-fps} ${mistimed-frame-count} ${vo-delayed-frame-count}")


def fail(msg: str) -> None:
    sys.exit(f"bench-video: {msg}")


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


def start_xvfb(work: Path) -> tuple[subprocess.Popen[bytes], str]:
    for num in range(90, 120):
        if not Path(f"/tmp/.X11-unix/X{num}").exists():
            display = f":{num}"
            break
    else:
        fail("no free X display number in 90..119")
    log = open(work / "xvfb.log", "wb")
    proc = subprocess.Popen(
        ["Xvfb", display, "-screen", "0", "1920x1080x24", "-nolisten", "tcp"],
        stdout=log, stderr=subprocess.STDOUT,
    )
    deadline = time.monotonic() + 5.0
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            fail(f"Xvfb {display} exited with code {proc.returncode}")
        if Path(f"/tmp/.X11-unix/X{display[1:]}").exists():
            return proc, display
        time.sleep(0.02)
    proc.kill()
    fail(f"Xvfb {display} did not become ready")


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


def base_env(work: Path, display: str) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items()
           if k not in ("WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS",
                        "XDG_RUNTIME_DIR", "XDG_STATE_HOME", "XDG_CONFIG_HOME")}
    runtime = work / "runtime"
    state = work / "state"
    runtime.mkdir(mode=0o700, exist_ok=True)
    state.mkdir(exist_ok=True)
    os.chmod(runtime, 0o700)
    env.update({
        "DISPLAY": display,
        "XDG_RUNTIME_DIR": str(runtime),
        "XDG_STATE_HOME": str(state),
    })
    return env


def reset_state(work: Path) -> None:
    state = work / "state"
    shutil.rmtree(state, ignore_errors=True)
    state.mkdir(exist_ok=True)


def common_args(hwdec: str) -> list[str]:
    # Shared headless output/input setup only: no config, null audio, forced
    # window. Each player keeps its own frontend (blood-mp applies its built-in
    # defaults plus the Blood ASS controller; mpv keeps its default OSC/scripts),
    # so this is a fair "player as a user runs it" comparison, not a bare-engine
    # benchmark. No resume prompt or session D-Bus is involved.
    return ["--no-config", "--vo=x11", f"--hwdec={hwdec}", "--ao=null", "--mute=yes",
            "--force-window=yes"]


def reference_extra(binary: str, mpv: str) -> list[str]:
    return []


def measure_startup(binary: str, mpv: str, video: str, env: dict[str, str], work: Path,
                    hwdec: str, length: float) -> float:
    reset_state(work)
    argv = [binary, *common_args(hwdec), *reference_extra(binary, mpv),
            f"--length={length}", "--terminal=yes", "--msg-level=all=no,cplayer=v", video]
    t0 = time.perf_counter_ns()
    proc = subprocess.Popen(argv, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, bufsize=1)
    first_ms: float | None = None
    try:
        assert proc.stdout is not None
        for line in proc.stdout:
            now = (time.perf_counter_ns() - t0) / 1e6
            if "first video frame after restart shown" in line:
                first_ms = now
        proc.wait(timeout=15)
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.wait()
    if proc.returncode != 0:
        fail(f"startup run failed for {binary} (exit {proc.returncode})")
    if first_ms is None:
        fail(f"startup run for {binary} never reported the first video frame")
    return first_ms


def parse_stat_line(line: str) -> dict[str, float | str]:
    parts = line.split()
    def num(i: int) -> float | str:
        if i >= len(parts):
            return "unavailable"
        try:
            return float(parts[i])
        except ValueError:
            return parts[i]
    return {"time_pos": num(1), "vo_drop": num(2), "dec_drop": num(3),
            "vf_fps": num(4), "mistimed": num(5), "delayed": num(6)}


def measure_playback(binary: str, mpv: str, video: str, env: dict[str, str], work: Path,
                     hwdec: str, length: float) -> dict:
    reset_state(work)
    argv = [binary, *common_args(hwdec), *reference_extra(binary, mpv),
            f"--length={length}", "--terminal=yes", f"--term-status-msg={STAT_MSG}", video]
    proc = subprocess.Popen(argv, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, bufsize=1)
    lines: list[str] = []
    decoder = "unknown"
    import threading
    def reader() -> None:
        nonlocal decoder
        assert proc.stdout is not None
        for line in proc.stdout:
            lines.append(line.rstrip())
            if "Using hardware decoding (" in line:
                decoder = line.split("Using hardware decoding (", 1)[1].split(")", 1)[0]
    thread = threading.Thread(target=reader, daemon=True)
    thread.start()

    # Let startup settle, then sample memory, CPU and process metadata over a
    # steady playback window.
    time.sleep(1.0)
    if proc.poll() is not None:
        thread.join(timeout=1)
        fail(f"playback run for {binary} exited before steady playback (exit {proc.returncode})")
    pss_samples: list[float] = []
    rss_samples: list[float] = []
    threads = 0
    procs = 1
    cpu_pct: float | None = None
    if proc.poll() is None:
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
    thread.join(timeout=1)
    if proc.returncode not in (0,):
        fail(f"playback run for {binary} exited with code {proc.returncode}")
    stats = [parse_stat_line(l) for l in lines if l.startswith("STAT ")]
    vo_drop = max((s["vo_drop"] for s in stats if isinstance(s["vo_drop"], float)), default=0.0)
    dec_drop = max((s["dec_drop"] for s in stats if isinstance(s["dec_drop"], float)), default=0.0)
    vf_fps = [s["vf_fps"] for s in stats if isinstance(s["vf_fps"], float)]
    if not pss_samples or not rss_samples or cpu_pct is None:
        fail(f"playback sampling for {binary} did not collect enough data")
    return {
        "decoder": decoder,
        "vo_drop": vo_drop, "dec_drop": dec_drop,
        "vf_fps": statistics.median(vf_fps) if vf_fps else None,
        "pss_median": statistics.median(pss_samples), "pss_max": max(pss_samples),
        "rss_median": statistics.median(rss_samples), "rss_max": max(rss_samples),
        "cpu_pct": cpu_pct, "threads": threads, "procs": procs,
    }


def measure_idle(binary: str, mpv: str, env: dict[str, str], work: Path,
                 hwdec: str, seconds: float) -> dict:
    reset_state(work)
    argv = [binary, *common_args(hwdec), *reference_extra(binary, mpv),
            "--idle=yes", "--terminal=no"]
    proc = subprocess.Popen(argv, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        time.sleep(2.5)
        if proc.poll() is not None:
            fail(f"idle run for {binary} exited early with code {proc.returncode}")
        pss_samples: list[float] = []
        rss_samples: list[float] = []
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
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
    if not pss_samples or not rss_samples:
        fail(f"idle sampling for {binary} did not collect enough data")
    return {
        "pss_median": statistics.median(pss_samples), "pss_max": max(pss_samples),
        "rss_median": statistics.median(rss_samples), "rss_max": max(rss_samples),
        "cpu_pct": ((c1 - c0) / CLK) / (w1 - w0) * 100.0,
        "threads": threads, "procs": procs,
    }


def version_line(binary: str, flag: str) -> str:
    res = subprocess.run([binary, flag], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, timeout=10)
    for line in res.stdout.splitlines():
        if line.strip():
            return line.strip()
    return "unknown"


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


def main() -> None:
    (bin_path, mpv_path, runs_s, play_s, idle_s, hwdec, video_arg,
     max_startup_s, max_idle_pss_s, max_play_pss_s, max_play_cpu_s) = sys.argv[1:12]
    runs, play_seconds, idle_seconds = int(runs_s), float(play_s), float(idle_s)
    if runs < 1 or play_seconds < 3 or idle_seconds < 1:
        fail("run counts and durations must be positive (play >= 3 s)")
    max_startup = parse_limit("BENCH_MAX_STARTUP_MS", max_startup_s)
    max_idle_pss = parse_limit("BENCH_MAX_IDLE_PSS_MB", max_idle_pss_s)
    max_play_pss = parse_limit("BENCH_MAX_PLAY_PSS_MB", max_play_pss_s)
    max_play_cpu = parse_limit("BENCH_MAX_PLAY_CPU", max_play_cpu_s)
    print(f"bench-video: blood-mp version: {version_line(bin_path, '--version')}", file=sys.stderr)
    print(f"bench-video: mpv version: {version_line(mpv_path, '--version')}", file=sys.stderr)

    with tempfile.TemporaryDirectory(prefix="blood-mp-bench-") as td:
        work = Path(td)
        video = Path(video_arg) if video_arg else work / "fixture-1080p60.mp4"
        if not video_arg:
            make_fixture(video)
        if not video.is_file():
            fail(f"BENCH_VIDEO not found: {video}")
        probe = subprocess.run(
            ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
             "stream=codec_name,width,height,r_frame_rate", "-show_entries",
             "format=duration,size", "-of", "json", str(video)],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        info = json.loads(probe.stdout) if probe.returncode == 0 else {}
        stream = (info.get("streams") or [{}])[0]
        fmt = info.get("format") or {}
        print(f"bench-video: fixture={video}", file=sys.stderr)
        print(f"bench-video: video={stream.get('codec_name','?')} "
              f"{stream.get('width','?')}x{stream.get('height','?')}@{stream.get('r_frame_rate','?')} "
              f"duration={float(fmt.get('duration', 0.0)):.2f}s "
              f"size={int(fmt.get('size', 0)) / 1e6:.1f}MB", file=sys.stderr)

        xvfb, display = start_xvfb(work)
        env = base_env(work, display)
        binaries = [("blood-mp", bin_path), ("mpv", mpv_path)]
        samples: dict[str, dict[str, list]] = {
            name: {"startup": [], "play": [], "idle": []} for name, _ in binaries
        }
        try:
            for run in range(runs):
                order = binaries if run % 2 == 0 else list(reversed(binaries))
                for name, binary in order:
                    reset_state(work)
                    samples[name]["startup"].append(measure_startup(
                        binary, mpv_path, str(video), env, work, hwdec, 0.4))
                    play = measure_playback(binary, mpv_path, str(video), env, work,
                                            hwdec, play_seconds)
                    samples[name]["play"].append(play)
                    idle = measure_idle(binary, mpv_path, env, work, hwdec, idle_seconds)
                    samples[name]["idle"].append(idle)
                    if run == 0 and name == "blood-mp":
                        print(f"bench-video: decoder: {play['decoder']}", file=sys.stderr)
        finally:
            xvfb.terminate()
            try:
                xvfb.wait(timeout=3)
            except subprocess.TimeoutExpired:
                xvfb.kill()
                xvfb.wait()

        def med(values: list[float]) -> float:
            return statistics.median(values)

        rows = []
        for name, _ in binaries:
            s = samples[name]
            plays = s["play"]
            idles = s["idle"]
            rows.append({
                "name": name,
                "startup": med(s["startup"]),
                "idle_pss": med([x["pss_median"] for x in idles]),
                "idle_pss_max": max(x["pss_max"] for x in idles),
                "idle_rss": med([x["rss_median"] for x in idles]),
                "idle_cpu": med([x["cpu_pct"] for x in idles]),
                "play_pss": med([x["pss_median"] for x in plays]),
                "play_pss_max": max(x["pss_max"] for x in plays),
                "play_rss": med([x["rss_median"] for x in plays]),
                "play_cpu": med([x["cpu_pct"] for x in plays]),
                "vo_drop": max(x["vo_drop"] for x in plays),
                "dec_drop": max(x["dec_drop"] for x in plays),
                "vf_fps": med([x["vf_fps"] for x in plays if x["vf_fps"] is not None]),
                "threads_play": med([x["threads"] for x in plays]),
                "threads_idle": med([x["threads"] for x in idles]),
                "procs": max(x["procs"] for x in plays),
            })
        print(f"bench-video: runs={runs} play={play_seconds:g}s idle={idle_seconds:g}s "
              f"hwdec={hwdec} x11_sw_vo=yes", file=sys.stderr)
        print()
        print("| Metric | blood-mp | mpv |")
        print("|---|---:|---:|")
        def line(label: str, key: str, fmt: str) -> None:
            vals = " | ".join(fmt.format(r[key]) for r in rows)
            print(f"| {label} | {vals} |")
        line("Startup to first frame (ms, median)", "startup", "{:.1f}")
        line(f"Idle PSS (MB, median over {idle_seconds:g} s)", "idle_pss", "{:.1f}")
        line("Idle PSS (MB, peak)", "idle_pss_max", "{:.1f}")
        line("Idle RSS (MB, median)", "idle_rss", "{:.1f}")
        line(f"Idle CPU (one core, {idle_seconds:g} s, %)", "idle_cpu", "{:.2f}")
        line("Playing PSS (MB, median)", "play_pss", "{:.1f}")
        line("Playing PSS (MB, peak)", "play_pss_max", "{:.1f}")
        line("Playing RSS (MB, median)", "play_rss", "{:.1f}")
        line("Playing CPU (one core, %)", "play_cpu", "{:.1f}")
        line("Video frames dropped", "vo_drop", "{:.0f}")
        line("Decoder frames dropped", "dec_drop", "{:.0f}")
        line("Estimated video FPS", "vf_fps", "{:.1f}")
        line("Threads while idle (median)", "threads_idle", "{:.0f}")
        line("Threads while playing (median)", "threads_play", "{:.0f}")
        line("Processes", "procs", "{:.0f}")
        print()

        blood_row = next(r for r in rows if r["name"] == "blood-mp")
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
            actual = blood_row[key]
            if actual > limit:
                exceeded = True
                print(f"bench-video: guardrail FAIL {env_name}: {label} {actual:.1f} {unit} "
                      f"> {limit:g} {unit}", file=sys.stderr)
            else:
                print(f"bench-video: guardrail OK {env_name}: {label} {actual:.1f} {unit} "
                      f"<= {limit:g} {unit}", file=sys.stderr)
        if exceeded:
            sys.exit("bench-video: guardrail check failed")


if __name__ == "__main__":
    main()
PY
