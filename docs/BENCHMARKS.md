# Benchmarks

Headless comparison of `blood-mp` against the system `mpv` on the same host and
libmpv build. These numbers characterize startup and headless playback only;
they are **not** a GPU/GUI rendering benchmark and are **single-host**
measurements specific to the machine and run below — do not treat them as
cross-machine claims. Run `scripts/bench.sh` locally for your own hardware and
software.

## How to reproduce

```sh
blood build -o build/blood-mp
scripts/bench.sh
```

`scripts/bench.sh` prints the markdown table directly. It accepts:

- `BIN` — blood-mp binary (default `build/blood-mp`)
- `MPV_BIN` — reference mpv binary (default `mpv` on `PATH`)
- `BENCH_STARTUP_RUNS` — runs of `--version` per binary (default 15)
- `BENCH_PLAYBACK_RUNS` — runs of the playback command per binary (default 3)
- `BENCH_DURATION` — `testsrc2` duration in seconds (default 2)

## Environment

- **Date:** 2026-12-29
- **blood-mp:** `0.1.0`, built from `3277ef7` (branch `w1/verify`; `src/` identical to
  `3277ef7`; recorded before the final v0.1 runtime-integration merge, whose playback path and
  player defaults are unchanged) with Blood 0.0.26, clang 23.1.7, lld 23.1.7, linked against the
  system libmpv 0.42.0 (client API 2.6.0).
- **Reference:** system `mpv v0.42.0` (`/run/current-system/sw/bin/mpv`), same
  libmpv/FFmpeg stack.
- **Host:** 12th Gen Intel Core i5-12450H (12 logical CPUs), 15 GiB RAM, NixOS
  27.05.20261226.08188e7, kernel 7.4.0, x86_64. The host was shared during
  measurement, so wall-clock figures vary with load.

## Measured results

Final run of `./scripts/bench.sh` with default settings
(`BENCH_STARTUP_RUNS=15`, `BENCH_PLAYBACK_RUNS=3`, `BENCH_DURATION=2`):

| Binary | Command | n | Median wall (ms) | Median CPU (ms) | Max RSS (MB) |
|---|---|---:|---:|---:|---:|
| blood-mp | `--version` | 15 | 33.4 | 32.8 | 45.3 |
| mpv | `--version` | 15 | 38.3 | 38.6 | 50.7 |
| blood-mp | `--no-config --vo=null --ao=null av://lavfi:testsrc2=duration=2` | 3 | 2048.0 | 97.5 | 61.4 |
| mpv | `--no-config --vo=null --ao=null av://lavfi:testsrc2=duration=2` | 3 | 2065.9 | 165.9 | 71.2 |

Earlier runs in this session showed the same picture within noise (for example
`--version` wall 34–37 ms for blood-mp vs 38–42 ms for mpv, max RSS 45–46 MB vs
50–51 MB; playback CPU roughly 95–100 ms vs 160–170 ms). Expect run-to-run
variation from CPU frequency scaling and host load.

## Methodology

- Each sample is spawned directly with `os.posix_spawn`, stdout/stderr sent to
  `/dev/null`, and reaped with `wait4(2)`. Wall time is
  `time.perf_counter_ns()` around spawn+wait; CPU is `ru_utime + ru_stime`;
  max RSS is `ru_maxrss` (KiB on Linux, reported as MiB, maximum across the
  runs). No shell or wrapper process is included.
- `--version`: one discarded warm-up run per binary, then 15 timed runs.
  Reported wall and CPU are medians, RSS is the maximum.
- Playback: `av://lavfi:testsrc2=duration=2` (finite, 2 s of synthetic video,
  no audio stream) with `--no-config --vo=null --ao=null`, 3 timed runs per
  binary (no warm-up). Reported wall and CPU are medians, RSS is the maximum.
  Wall time is dominated by the 2 s media clock; CPU and RSS are the
  interesting columns.
- No display, Wayland compositor, GPU, or audio device is used. Nothing is
  written to the repo; the script only reads binaries and prints a table.

## Caveats

- **Startup is shared-library loading, not Blood code.** Both binaries link
  libmpv and therefore dynamically load FFmpeg and libplacebo at process start
  (~33–45 ms, ~45–51 MB RSS on this host). `--version` never uses playback, so
  these figures mostly measure the dynamic loader and shared libraries; the
  small difference between the two binaries is within the same ballpark.
- **Same engine underneath.** `blood-mp` is a libmpv frontend, exactly like
  `mpv`. Decoding, demuxing, filters and output are the same FFmpeg/libmpv
  code; differences in CPU/RSS reflect the frontend defaults and event loop,
  not a different decoder.
- **Reference invocation uses mpv defaults.** The command above is identical
  for both binaries as specified, but `blood-mp` applies its built-in player
  defaults (`load-scripts=no`, `osc=no`, `osd-bar=no`, `terminal=no`,
  `ytdl=no`, etc.) while `mpv --no-config` still enables its default frontend
  features (built-in OSC/scripts, terminal status output). That likely explains
  much of mpv's higher playback CPU and RSS here; this benchmark is "player as
  invoked", not an isolated libmpv library comparison.
- **No GUI/overlay cost measured.** `vo=null` does not create a window, does
  not run `vo=wlshm`/`gpu-next` rendering and does not exercise the ASS
  controller overlay, libass rasterization, or the Wayland compositor. Visible
  overlay CPU is not included in this table.
- **Synthetic media only.** `lavfi` testsrc2 is not representative of real
  codecs, containers, subtitles, hardware decoding, or seek-heavy workloads.
- **Single-host measurements only.** Everything on this page was measured on the
  one machine above while it was shared; wall-clock figures vary with load and
  should not be generalized to other hardware, distributions, or libmpv builds.
  Run `scripts/bench.sh` locally for your own setup and compare like-for-like.
