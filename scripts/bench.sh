#!/usr/bin/env bash
# shellcheck disable=SC2317,SC2329
# Headless benchmark: blood-mp vs system mpv.
#
# Prints a markdown table with startup (--version) and headless playback
# metrics: median wall time, median CPU time (user+sys) and max RSS.
# No GUI, display, or audio device is touched (vo=null ao=null).
#
# Usage:
#   scripts/bench.sh
#   BIN=build/blood-mp MPV_BIN=mpv scripts/bench.sh
#
# Environment overrides:
#   BIN                   blood-mp binary (default: <repo>/build/blood-mp)
#   MPV_BIN               reference mpv binary (default: mpv from PATH)
#   BENCH_STARTUP_RUNS    runs for --version (default: 15)
#   BENCH_PLAYBACK_RUNS   runs for playback (default: 3)
#   BENCH_DURATION        testsrc2 duration in seconds (default: 2)
#
# Each run is spawned directly (os.posix_spawn) and reaped with wait4(2) so
# wall/CPU/RSS include process startup and all mpv threads, with no shell in
# between. stdout is only the markdown table; version info goes to stderr.
set -euo pipefail

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

BIN_ARG=${BIN:-$ROOT/build/blood-mp}
MPV_ARG=${MPV_BIN:-mpv}
STARTUP_RUNS=${BENCH_STARTUP_RUNS:-15}
PLAYBACK_RUNS=${BENCH_PLAYBACK_RUNS:-3}
DURATION=${BENCH_DURATION:-2}

BIN_PATH=$(command -v "$BIN_ARG" 2>/dev/null || true)
if [ -z "$BIN_PATH" ]; then
  printf 'bench: blood-mp binary not found/executable: %s\n' "$BIN_ARG" >&2
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
MPV_PATH=$(command -v "$MPV_ARG" 2>/dev/null || true)
if [ -z "$MPV_PATH" ]; then
  printf 'bench: reference mpv binary not found/executable: %s\n' "$MPV_ARG" >&2
  printf 'Install mpv or set MPV_BIN=/path/to/mpv\n' >&2
  exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
  printf 'bench: python3 is required\n' >&2
  exit 2
fi

printf 'bench: blood-mp=%s\n' "$BIN_PATH" >&2
printf 'bench: mpv=%s\n' "$MPV_PATH" >&2

python3 - "$BIN_PATH" "$MPV_PATH" "$STARTUP_RUNS" "$PLAYBACK_RUNS" "$DURATION" <<'PY'
from __future__ import annotations

import os
import signal
import statistics
import subprocess
import sys
import time


class BenchTimeout(RuntimeError):
    pass


def _on_alarm(_signum, _frame):
    raise BenchTimeout("process exceeded 60 s time limit")


def measure(argv: list[str]) -> tuple[float, float, float, int]:
    """Run argv once; return (wall_ms, cpu_ms, max_rss_mb, exit_code)."""
    devnull = os.open(os.devnull, os.O_WRONLY)
    actions = [
        (os.POSIX_SPAWN_DUP2, devnull, 1),
        (os.POSIX_SPAWN_DUP2, devnull, 2),
    ]
    env = dict(os.environ)
    old_handler = signal.signal(signal.SIGALRM, _on_alarm)
    pid = None
    try:
        signal.setitimer(signal.ITIMER_REAL, 60.0)
        t0 = time.perf_counter_ns()
        pid = os.posix_spawn(argv[0], argv, env, file_actions=actions)
        _, status, ru = os.wait4(pid, 0)
        t1 = time.perf_counter_ns()
    except BaseException:
        if pid is not None:
            try:
                os.kill(pid, signal.SIGKILL)
                os.wait4(pid, 0)
            except OSError:
                pass
        raise
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0.0)
        signal.signal(signal.SIGALRM, old_handler)
        os.close(devnull)
    code = os.waitstatus_to_exitcode(status)
    wall_ms = (t1 - t0) / 1e6
    cpu_ms = (ru.ru_utime + ru.ru_stime) * 1000.0
    rss_mb = ru.ru_maxrss / 1024.0  # ru_maxrss is KiB on Linux
    return wall_ms, cpu_ms, rss_mb, code


def run_samples(label: str, argv: list[str], runs: int, warmup: int) -> list[tuple[float, float, float]]:
    for _ in range(warmup):
        _, _, _, code = measure(argv)
        if code != 0:
            sys.exit(f"bench: warm-up {label} failed with exit code {code}: {' '.join(argv)}")
    samples: list[tuple[float, float, float]] = []
    for _ in range(runs):
        wall, cpu, rss, code = measure(argv)
        if code != 0:
            sys.exit(f"bench: {label} failed with exit code {code}: {' '.join(argv)}")
        samples.append((wall, cpu, rss))
    return samples


def summarize(samples: list[tuple[float, float, float]]) -> tuple[float, float, float]:
    walls = sorted(s[0] for s in samples)
    cpus = sorted(s[1] for s in samples)
    max_rss = max(s[2] for s in samples)
    return statistics.median(walls), statistics.median(cpus), max_rss


def version_banner(argv0: str, flag: str) -> str:
    res = subprocess.run([argv0, flag], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10)
    lines = [line.strip() for line in res.stdout.splitlines() if line.strip()]
    return lines[0] if lines else "unknown"


def main() -> int:
    bin_path, mpv_path = sys.argv[1], sys.argv[2]
    startup_runs = int(sys.argv[3])
    playback_runs = int(sys.argv[4])
    duration_arg = sys.argv[5]
    duration = float(duration_arg)
    if startup_runs < 1 or playback_runs < 1 or duration <= 0:
        sys.exit("bench: run counts and duration must be positive")

    print(f"bench: blood-mp version: {version_banner(bin_path, '--version')}", file=sys.stderr)
    print(f"bench: mpv version: {version_banner(mpv_path, '--version')}", file=sys.stderr)

    playback_src = f"av://lavfi:testsrc2=duration={duration_arg}"
    playback_argv = ["--no-config", "--vo=null", "--ao=null", playback_src]
    playback_label = " ".join(playback_argv)

    rows = []
    for label, binary, warmup in (("blood-mp", bin_path, 1), ("mpv", mpv_path, 1)):
        samples = run_samples(f"{label} --version", [binary, "--version"], startup_runs, warmup)
        wall, cpu, rss = summarize(samples)
        rows.append((label, "`--version`", startup_runs, wall, cpu, rss))
    for label, binary in (("blood-mp", bin_path), ("mpv", mpv_path)):
        samples = run_samples(f"{label} playback", [binary, *playback_argv], playback_runs, 0)
        wall, cpu, rss = summarize(samples)
        rows.append((label, f"`{playback_label}`", playback_runs, wall, cpu, rss))

    print("| Binary | Command | n | Median wall (ms) | Median CPU (ms) | Max RSS (MB) |")
    print("|---|---|---:|---:|---:|---:|")
    for label, command, n, wall, cpu, rss in rows:
        print(f"| {label} | {command} | {n} | {wall:.1f} | {cpu:.1f} | {rss:.1f} |")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except BenchTimeout as exc:
        sys.exit(f"bench: {exc}")
PY
