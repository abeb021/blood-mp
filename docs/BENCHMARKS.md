# Benchmarks

Single-host measurements of **blood-mp** on real 1080p60 video playback, plus the older
headless startup/synthetic-playback comparison. All figures are specific to the machine,
build and run described below; they are not cross-machine claims. Run the scripts locally
for your own hardware and software.

- **Real-video playback (X11)** (`scripts/bench-video.sh`): real 1920×1080 60 fps H.264/AAC
  clip, headless Xvfb X11 output, VAAPI decode, measured startup, idle and playing PSS/RSS, CPU,
  dropped frames, threads and process count.
- **Real-video playback (Wayland/GPU)** (`scripts/bench-video-wayland.sh`): the same metrics
  inside an isolated headless Weston (`gl`) session using `gpu-next` and direct VAAPI decode,
  without Xvfb/X11.
- **Headless startup/synthetic** (`scripts/bench.sh`): `--version` startup and null-output
  `testsrc2` playback, no window or overlay rendering.

## Regression guardrails

Two lightweight guardrails keep the optimization work from regressing; neither changes what
is measured.

### Binary size budget (`scripts/check-size.sh`)

`scripts/check-size.sh` reports the built binary's file size, the percentage of its budget
used, remaining headroom, and (on Linux ELF with binutils `size -A`) a largest-first section
breakdown. It exits `1` when the binary exceeds the budget and `2` for invalid arguments or an
unreadable binary. Linux CI and the Linux release job run it on `build/blood-mp` before
packaging; run it locally after building:

```sh
blood build -o build/blood-mp
scripts/check-size.sh
scripts/check-size.sh --binary build/blood-mp --max-bytes 819200
BLOOD_MP_MAX_BYTES=819200 scripts/check-size.sh
```

The default budget is **819,200 bytes (800 KiB)** (`BLOOD_MP_MAX_BYTES` or `--max-bytes`
overrides it). Baseline on 2027-01-01 after the size-optimized build
(`blood build --release --opt=z --lto=full --strip-blame`):
**700,808 bytes (684.4 KiB)**, 85.5% of budget with 115.6 KiB headroom. The non-LTO fallback
(`--release --opt=z --strip-blame`, used when `BLOOD_CC` is not Clang-named) is ~744 KB;
the Nix `BLOOD_CPU=generic` LTO build is ~0.70 MB. Top sections of the Linux x86_64 LTO
build (Blood 0.0.26, clang/lld 23.1.7):

| Section | Bytes | Share |
|---|---:|---:|
| `.text` | 622,066 | 88.76% |
| `.rodata` | 62,899 | 8.98% |
| `.data.rel.ro` | 4,112 | 0.59% |
| `.tbss` | 2,664 | 0.38% |
| `.dynsym` | 2,472 | 0.35% |
| `.rela.dyn` | 2,280 | 0.33% |
| `.relro_padding` | 1,928 | 0.28% |

The remaining sections are reported by the script. Change the budget only deliberately when a
feature's size cost is justified; the section report makes unexpected `.text` or metadata
growth visible in review. Other platforms still get the file-size budget check; section
breakdown requires GNU binutils `size -A` on ELF.

### Playback thresholds (`scripts/bench-video.sh`, `scripts/bench-video-wayland.sh`)

Both real-video benchmarks accept optional threshold environment variables:

- `BENCH_MAX_STARTUP_MS` — fail if blood-mp's median startup to first frame exceeds this.
- `BENCH_MAX_IDLE_PSS_MB` — fail if blood-mp's median idle PSS exceeds this.
- `BENCH_MAX_PLAY_PSS_MB` — fail if blood-mp's median playing PSS exceeds this.
- `BENCH_MAX_PLAY_CPU` — fail if blood-mp's median playing CPU (percent of one core) exceeds this.

All four are unset by default, so normal runs and measurement semantics are unchanged. When
set, the script still prints the full markdown table first, then reports each check to stderr
and exits nonzero if any limit was exceeded. Values must be positive numbers. Example local
guardrail run (tune limits to your host; the figures above are single-host measurements on a
shared machine):

```sh
BENCH_MAX_STARTUP_MS=150 BENCH_MAX_IDLE_PSS_MB=60 BENCH_MAX_PLAY_PSS_MB=145 \
  BENCH_MAX_PLAY_CPU=220 scripts/bench-video.sh
```

The same variables work for `scripts/bench-video-wayland.sh` (tune the CPU and startup limits
to the Wayland/GPU path; absolute startup includes the Weston/Wayland/EGL handshake). Only
blood-mp's medians are checked (mpv remains the reference column); peak PSS stays
informational because it varies more between runs on a shared host.

## Real-video playback (`scripts/bench-video.sh`)

### How to reproduce

```sh
scripts/dev build          # optimized release build -> build/blood-mp
scripts/bench-video.sh

# Or point at a real local 1080p60 clip:
BENCH_VIDEO=/path/to/1080p60.mp4 scripts/bench-video.sh
```

`scripts/bench-video.sh` prints a markdown table directly. It accepts:

- `BIN` — blood-mp binary (default `build/blood-mp`)
- `MPV_BIN` — reference mpv binary (default `mpv` on `PATH`)
- `BENCH_VIDEO` — real 1080p60 H.264/AAC clip; when unset the script generates a
  deterministic 12 s 1920×1080@60 H.264/AAC fixture with `ffmpeg` in a temp dir
- `BENCH_RUNS` — alternating runs per binary (default 3)
- `BENCH_PLAY_SECONDS` — seconds of video played per run (default 10)
- `BENCH_IDLE_SECONDS` — idle CPU/memory window per run (default 10)
- `BENCH_HWDEC` — `hwdec` mode passed to both binaries (default `auto-safe`)
- `BENCH_MAX_STARTUP_MS`, `BENCH_MAX_IDLE_PSS_MB`, `BENCH_MAX_PLAY_PSS_MB` — optional
  blood-mp threshold checks; unset by default (see [Regression guardrails](#regression-guardrails))

Requirements: Linux (`/proc`), `Xvfb`, `python3`, and `ffmpeg`/`ffprobe` (for the default
fixture and metadata). Every run gets a fresh private `XDG_STATE_HOME` and
`XDG_RUNTIME_DIR` under a temp dir, with `WAYLAND_DISPLAY`, `DISPLAY` and the session D-Bus
address from the live desktop removed; the live session is never touched.

Both binaries share only the headless output/input setup:

```text
--no-config --vo=x11 --hwdec=auto-safe --ao=null --mute=yes --force-window=yes
```

Each keeps its own frontend: blood-mp applies its built-in defaults (`load-scripts=no`,
`osc=no`, `osd-bar=no`, `terminal=no`, etc.) and draws the Blood ASS controller overlay;
mpv runs with its default OSC/Lua scripts, OSD bar and key handling. This is a full "player as
a user runs it" comparison on the same libmpv/FFmpeg/libass stack, not a stripped bare-engine
reference. The delta between the columns reflects the two frontends, not different decoders.

### Environment

- **Date:** 2026-12-30
- **blood-mp:** `0.2.0` build of current main (title in the bottom bar control row,
  wheel-over-video zoom), built with Blood 0.0.26, clang 23.1.7, lld 23.1.7, linked against
  system libmpv 0.42.0 (client API 2.6.0).
- **Reference:** system `mpv v0.42.0` (`/run/current-system/sw/bin/mpv`), same
  libmpv/FFmpeg/libass stack, launched with its default OSC/scripts frontend.
- **Host:** 12th Gen Intel Core i5-12450H (12 logical CPUs), 15 GiB RAM, NixOS
  `27.05.20261226.08188e7`, kernel 7.4.0, x86_64. The host was shared during measurement,
  so CPU and dropped-frame figures vary with load.
- **Fixture:** the 41 s launch master: 1920×1080, 60 fps, H.264 High yuv420p (~26 Mbps),
  AAC stereo, 41.00 s, 139.6 MB
  (`sha256 76581d755e977e95bde6f6f98568a0535cada38983975797296053af95129a5c`).
- **Output path:** isolated Xvfb 1920×1080×24 display with mpv's `x11` software video
  output; `--hwdec=auto-safe` selected VAAPI decode (`vaapi-copy`). No Wayland compositor,
  GPU output (`gpu-next`) or audio device is used.

### Measured results

Run of `BENCH_RUNS=3 BENCH_VIDEO=… scripts/bench-video.sh` (10 s playback window, 10 s idle
window, 3 alternating runs, medians unless noted):

| Metric | blood-mp | mpv (default frontend) |
|---|---:|---:|
| Startup to first frame (ms, median) | 103.2 | 117.3 |
| Idle PSS (MB, median over 10 s) | 51.9 | 52.3 |
| Idle PSS (MB, peak) | 52.0 | 52.3 |
| Idle RSS (MB, median) | 75.7 | 76.6 |
| Idle CPU (one core, 10 s, %) | 0.00 | 0.00 |
| Playing PSS (MB, median) | 122.4 | 125.6 |
| Playing PSS (MB, peak) | 128.5 | 132.2 |
| Playing RSS (MB, median) | 149.0 | 153.0 |
| Playing CPU (one core, %) | 165.6 | 155.2 |
| Video frames dropped | 0 | 0 |
| Decoder frames dropped | 0 | 0 |
| Estimated video FPS | 60.0 | 60.0 |
| Threads while idle (median) | 20 | 21 |
| Threads while playing (median) | 27 | 29 |
| Processes | 1 | 1 |

The launch film's performance module uses rounded medians from an earlier 3-run capture on
the same fixture before the 0.2.0+ optimization pass: **0.10 s** startup to first frame,
**<0.1 %** idle CPU on one core (0 ticks over 10 s; below the 10 ms `/proc` tick resolution),
**53 MB** idle PSS, **141 MB** playing PSS (peak 147 MB), **0** dropped frames at **60 fps**,
and **1** process. Shared-host PSS varies by a few MB between runs (shared library pages are
divided between processes mapping the same libmpv/FFmpeg/libass libraries). The table reports
both binaries because `mpv` is the reference full player on the same engine; the film
presents blood-mp's own numbers.

The 0.2.0+ optimization pass added `--release --opt=z --lto=full --strip-blame` release builds
(1.31 MB → 0.68 MB ELF, Nix generic ~0.70 MB, tarball payload down ~39%), deferred sidecar and
text-section setup, installed input sections before `loadfile` and deferred interactive
observations until `Loaded`, skipped the full-frame ASS overlay until the user asks for it
(saving ~15 MB RSS when watching without the overlay), and removed most Blood-side draw/input
allocation churn (2 allocations per main controls draw instead of 354). Startup, idle
PSS/RSS, playing PSS/RSS and peak memory all improve in this capture; playing CPU varies by
about ±10 pp on the shared host between captures (here 165.6% vs 155.2%, earlier 108.7% vs
106.7%), with both players at 60 fps and zero dropped frames.

### Methodology

- **Startup to first frame:** each binary is spawned with `--length=0.4`,
  `--terminal=yes --msg-level=all=no,cplayer=v`; a reader records
  `time.perf_counter_ns()` from `posix_spawn`/`Popen` until libmpv emits
  `first video frame after restart shown` on its terminal output. Median of 3 runs.
- **Idle:** both run with `--idle=yes` and no input (blood-mp shows its idle card; mpv shows
  an empty forced window). After a 2.5 s settle, PSS (`/proc/<pid>/smaps_rollup`) and RSS
  (`/proc/<pid>/status` `VmRSS`) are sampled every 0.2 s for 10 s, and CPU ticks from
  `/proc/<pid>/stat` (utime+stime) are divided by elapsed wall time and `CLK_TCK` to give
  percent of one core. Reported medians are medians across runs; peak is the maximum sample.
- **Playing:** 10 s of playback (`--length=10`) with a terminal status message sampling
  `time-pos`, `frame-drop-count`, `decoder-frame-drop-count`, `estimated-vf-fps`,
  `mistimed-frame-count` and `vo-delayed-frame-count` once per second. After 1 s of startup
  settling, PSS, RSS, thread count and child count are sampled every 0.1 s for up to 5 s,
  and CPU ticks are measured across that window. Report values are medians across runs;
  dropped frames are maxima of the per-run status maxima.
- **Processes** is `1 +` descendants found via `/proc/<pid>/task/*/children`; libmpv
  threads are not counted as processes. Both binaries run single-process.
- Nothing is written to the repository; the script only reads binaries, the fixture and
  `/proc`, and prints a table to stdout (metadata to stderr).

### Caveats

- **X11 software video output, not GPU output.** Xvfb has no GL/Vulkan context; both
  binaries render through mpv's legacy `x11` VO (software scaling and Xlib blitting) and
  decode via VAAPI-copy. A real Wayland session with `gpu-next` will use different CPU and
  memory figures. Playing CPU here is frontend + software presentation overhead, not a
  GPU rendering claim.
- **Full frontends compared, not a bare engine.** Both players run `--no-config --vo=x11
  --ao=null`; blood-mp adds its Blood ASS controller overlay, while mpv keeps its default
  OSC/scripts frontend. The ~11 MB playing PSS delta is the live full-screen ASS overlay
  (compositing/font buffers), not extra decoding or a slower pipeline. If you want a
  stripped bare-engine comparison, run `mpv` manually without OSC/scripts; the script's
  purpose is to compare the players as users run them.
- **Shared host.** The machine was shared during measurement. CPU percentages, dropped
  frames and shared-page PSS vary with load and with which other processes map the same
  libraries; startup is stable within a few milliseconds. The script prints its own per-run
  metadata and can be rerun.
- **Fixture is real encoded video.** Content is the 41 s launch master, not a synthetic
  `lavfi` loop, but it is still one H.264/AAC clip; results for 4K, HDR, AV1 or heavily
  seeked playback will differ.
- **No audio device.** `--ao=null --mute=yes` removes audio output cost and device
  dependencies; audio decode/resample still runs in libmpv.
- **Single-host measurements only.** Compare only like-for-like on the same host, kernel,
  libmpv/FFmpeg and flags. Do not generalize these numbers to other hardware or libmpv
  builds.

## Wayland + GPU experiments (headless Weston)

To check the real Linux desktop path (`gpu-next` + Wayland EGL + direct VAAPI) without touching the
live session, these experiments ran the same 41 s 1080p60 fixture with both players in an isolated
`weston --backend=headless --renderer=gl --width=1920 --height=1080 --refresh-rate=60000` session
on the Intel GPU (`renderD128`), with `--vo=gpu-next --hwdec=auto-safe --ao=null --mute=yes
--force-window=yes --framedrop=no`. Both used `vaapi[nv12]` direct hardware decode (no CPU copies).
"mpv default" keeps its default `gpu-api=auto` frontend (Vulkan on this host); "OpenGL" passes
`gpu-api=opengl`. Startup still measures spawn to first displayed frame; 3 alternating runs,
medians, unless noted. Absolute startup includes the headless Weston/Wayland/EGL handshake, so
compare columns/rows from this section with each other, not with the X11 table above.

`scripts/bench-video-wayland.sh` packages this setup (isolated Weston and player session, same
fixture/player flags, metrics and optional guardrails as `scripts/bench-video.sh`). The tables
below are captures from the original headless Weston experiments; rerun the script on your own
host/GPU for comparable local numbers.

### How to reproduce

```sh
scripts/dev build          # optimized release build -> build/blood-mp

# Deterministic 12 s 1080p60 fixture, or point at the 41 s launch master:
scripts/bench-video-wayland.sh
BENCH_VIDEO=/path/to/launch-master.mp4 scripts/bench-video-wayland.sh

# Explicit API/video-output comparison rows (same flags passed to both binaries):
BENCH_WL_EXTRA='--gpu-api=auto' BENCH_VIDEO=/path/to/clip.mp4 scripts/bench-video-wayland.sh
BENCH_WL_EXTRA='--gpu-api=opengl' BENCH_VIDEO=/path/to/clip.mp4 scripts/bench-video-wayland.sh
BENCH_WL_VO=wlshm BENCH_HWDEC=vaapi-copy BENCH_VIDEO=/path/to/clip.mp4 scripts/bench-video-wayland.sh
BENCH_WL_VO=null BENCH_HWDEC=vaapi-copy BENCH_VIDEO=/path/to/clip.mp4 scripts/bench-video-wayland.sh
```

The script starts one headless Weston session for the whole benchmark as
`weston --backend=headless --renderer=gl --width=1920 --height=1080 --refresh-rate=60000
--no-config --socket=wayland-test --idle-time=0` in a temp directory with private
`XDG_RUNTIME_DIR`, `HOME` and `XDG_CONFIG_HOME`, while the live session's `WAYLAND_DISPLAY`,
`DISPLAY`, `DBUS_SESSION_BUS_ADDRESS` and XDG paths are removed. Both binaries run with:

```text
--no-config --vo=gpu-next --hwdec=auto-safe --ao=null --mute=yes --force-window=yes --framedrop=no
```

`--framedrop=no` avoids false frame drops under headless Weston. blood-mp uses its Linux default
`gpu-api=opengl`; mpv's default `gpu-api=auto` selects Vulkan on this host. Each run alternates
binary order and reports medians; startup is spawn to the `first video frame after restart shown`
message, and idle/playing PSS, RSS, CPU, threads, processes, dropped frames and estimated FPS are
sampled as in `scripts/bench-video.sh`. The decoder and `VO:` lines are printed to stderr. Weston
and the temporary directory are always cleaned up on exit, failure or signal.

Environment for `scripts/bench-video-wayland.sh`:

- `BIN` — blood-mp binary (default `build/blood-mp`)
- `MPV_BIN` — reference mpv binary (default `mpv` on `PATH`)
- `BENCH_WESTON` — weston binary (default `weston` on `PATH`; missing weston exits with setup
  hints: `nix shell nixpkgs#weston --command scripts/bench-video-wayland.sh`, or
  `nix build nixpkgs#weston && BENCH_WESTON=$PWD/result/bin/weston ...`)
- `BENCH_VIDEO` — real 1080p60 H.264/AAC clip; when unset the script generates a deterministic
  12 s 1920×1080@60 fixture with `ffmpeg` in a temp dir
- `BENCH_RUNS` — alternating runs per binary (default 3)
- `BENCH_PLAY_SECONDS` — seconds of video played per run (default 10; playback `--length`)
- `BENCH_IDLE_SECONDS` — idle CPU/memory window per run (default 10)
- `BENCH_HWDEC` — `hwdec` mode passed to both binaries (default `auto-safe`)
- `BENCH_WL_VO` — video output passed to both binaries (default `gpu-next`)
- `BENCH_WL_EXTRA` — extra shell-like arguments passed to both binaries, e.g.
  `BENCH_WL_EXTRA='--gpu-api=opengl'`
- `BENCH_MAX_STARTUP_MS`, `BENCH_MAX_IDLE_PSS_MB`, `BENCH_MAX_PLAY_PSS_MB`,
  `BENCH_MAX_PLAY_CPU` — optional blood-mp guardrail thresholds, unset by default (the table
  prints first, then any exceeded limit exits nonzero; see
  [Regression guardrails](#regression-guardrails))

Requirements: Linux (`/proc`), `python3`, Weston with headless GL support, and `ffmpeg`/`ffprobe`
for the default fixture and metadata. Xvfb is not required. The fixture is still the 41 s launch
master for the tables below; a generated fixture gives the same pipeline but different decoded
content.

### As-shipped defaults (after Linux `gpu-api=opengl`, `cscale=bilinear`, Wayland vsync off)

Run with `scripts/bench-video-wayland.sh` (`BENCH_RUNS=3 BENCH_PLAY_SECONDS=10
BENCH_IDLE_SECONDS=5`, 3 alternating runs, medians):

| Metric | blood-mp (default OpenGL) | mpv default (Vulkan auto) |
|---|---:|---:|
| Startup to first frame (ms) | **123.5** | 227.4 |
| Idle PSS (MB) | **56.9** | 105.6 |
| Idle RSS (MB) | **110.7** | 148.6 |
| Playing PSS, 1080p60 (median) | **92.6** | 144.8 |
| Playing PSS, 1080p60 (peak) | **98.9** | 152.0 |
| Playing RSS (median) | **150.7** | 192.3 |
| Playing CPU (one core, %) | **14.6** | 18.4 |
| Dropped frames / FPS | 0 / 60.0 | 0 / 60.0 |
| Processes | 1 | 1 |

Absolute startup is sensitive to GPU shader/driver cache warmth on the shared host (earlier
cold-cache captures were 313 vs 588 ms for the same binaries); the relative gap and memory/CPU
figures hold. mpv's default Vulkan auto path is unchanged; explicit `--gpu-api=opengl` puts it
at ~252 ms startup but still ~5–7 MB higher resting memory than blood-mp's defaults.

### API comparison (same flags for both binaries)

| Path | Startup (ms) | Idle PSS (MB) | Playing PSS (MB) | Playing RSS (MB) | Playing CPU (%) | Drops |
|---|---:|---:|---:|---:|---:|---:|
| Wayland `gpu-next`, `gpu-api=auto` (Vulkan) | 509.9 vs 531.7 | 96.5 vs 100.7 | 135.7 vs 141.2 | 186.1 vs 192.7 | 9.9 vs 10.5 | 0 / 0 |
| Wayland `gpu-next`, `gpu-api=opengl` | 274.1 vs 252.1 | 55.8 vs 58.9 | 90.8 vs 96.2 | 149.6 vs 156.8 | 17.9 vs 11.4 | 0 / 0 |
| Wayland `vo=wlshm`, VAAPI-copy (1 run) | 211.4 vs 271.8 | 42.3 vs 46.5 | 102.6 vs 105.7 | 137.9 vs 141.9 | 255.7 vs 208.3 | 0 / 0 |
| `vo=null`, decode-only VAAPI-copy (1 run) | 136.9 vs 166.3 | 32.9 vs 35.9 | 90.5 vs 94.9 | 117.8 vs 126.7 | 31.5 vs 38.7 | 0 / 0 |

Each cell is blood-mp vs mpv. The `gpu-api=auto` row shows why Linux now defaults to OpenGL:
Vulkan startup is ~230 ms slower and idle/playing PSS are ~41/45 MB higher on this host, while
OpenGL keeps direct `vaapi[nv12]` hardware decode and drops playing PSS to the decode-only floor
(~90 MB). OpenGL uses more CPU than Vulkan (still only ~0.18 of one core), and `mpv` with explicit
OpenGL starts slightly sooner than blood-mp while using ~5–7 MB more memory. `wlshm` has the lowest
idle memory but costs ~2.5 cores of software scaling; `vo=null` confirms decode+audio alone needs
~90 MB PSS and ~32% of one core here. An explicit `--gpu-api=vulkan` or `mpv.conf` entry overrides
the Linux OpenGL default.

### Overlay visibility cost and `ui-visibility=always` fix

On Wayland `gpu-next` + OpenGL, 2 alternating runs of blood-mp while playing 1080p60:

| Overlay | Playing PSS (MB) | Playing RSS (MB) | Playing CPU (%) | Drops / FPS |
|---|---:|---:|---:|---:|
| Hidden (default startup) | 91.2 | 149.7 | 17.1 | 0 / 60.0 |
| Visible (`ui-visibility=always`) | 100.0 | 160.4 | 27.3 | 0 / 60.0 |

The visible controller costs ~9 MB PSS / ~11 MB RSS and ~10 percentage points of one core on this
GPU path, so starting hidden and waking on interaction is a real win. These experiments also
exposed a busy-loop bug: with `ui-visibility=always`, `wait_timeout` returned 0 forever after the
auto-hide deadline, spinning the Blood main thread at ~93% CPU (visible CPU was ~110% before the
fix, and ~27% after). `wait_timeout` now skips the auto-hide deadline for `always`, and a regression
assertion covers it.

### CPU follow-up: `cscale=bilinear` and Wayland internal vsync

Per-thread instruction/CPU profiling on the hidden-overlay Wayland GL path showed the residual
blood-mp CPU was **not** Blood's event loop: the `blood-mp` main thread was ~0.2M instructions/s
(<0.5%) while mpv's OpenGL `vo` thread was ~24M/s. Removing/time-throttling `time-pos`
observation changed total instructions by <1% (52.2M vs 52.6M), so that complexity was rejected.
Instead two mpv option defaults cut the VO work directly:

- **`cscale=bilinear`** (4:2:0 chroma upsample; luma scaling stays mpv's default lanczos) —
  removes ~7M instructions/s of per-frame chroma upsampling.
- **`wayland-internal-vsync=no`** on Linux + effective `gpu-api=opengl` (applied after libmpv
  init, runtime-probed with a `wayland-disable-vsync=yes` fallback for older libmpv) — cuts VO
  wakeups from ~220–240/s to ~60/s (~0.9M instructions/s). Both are overridable via
  `mpv.conf`/CLI.

Paired A/B (base vs optimized, same session, 3 alternating Wayland runs): startup 136.8→130.1 ms,
playing PSS 93.0→92.3 MB, RSS 151.1→150.4 MB, playing CPU 15.57→14.60%; pinned instruction rate
52.5–52.7M→44.7–44.8M/s (−15%), `vo` thread 24.1→16.3M/s (−32%); 0 dropped frames at 60 fps
throughout. Full details and the reproducible script are in the section above and
`scripts/bench-video-wayland.sh`.

## Headless startup and synthetic playback (`scripts/bench.sh`)

The original headless comparison measures `--version` startup and 2 s of synthetic
`av://lavfi:testsrc2=duration=2` with `--vo=null --ao=null`: no display, window, GPU or
overlay cost. Run `scripts/bench.sh`; it accepts `BIN`, `MPV_BIN`, `BENCH_STARTUP_RUNS`
(default 15), `BENCH_PLAYBACK_RUNS` (default 3) and `BENCH_DURATION` (default 2), and prints
the same table format.

### Environment (2026-12-29)

- **blood-mp:** `0.1.0`, built from `3277ef7` with Blood 0.0.26, clang 23.1.7, lld 23.1.7,
  linked against system libmpv 0.42.0 (client API 2.6.0).
- **Reference:** system `mpv v0.42.0` (`/run/current-system/sw/bin/mpv`), same
  libmpv/FFmpeg stack.
- **Host:** same 12th Gen Intel Core i5-12450H, 15 GiB RAM, NixOS
  `27.05.20261226.08188e7`, kernel 7.4.0, x86_64, shared during measurement.

### Measured results (2026-12-29)

Final run of `./scripts/bench.sh` with default settings (`BENCH_STARTUP_RUNS=15`,
`BENCH_PLAYBACK_RUNS=3`, `BENCH_DURATION=2`):

| Binary | Command | n | Median wall (ms) | Median CPU (ms) | Max RSS (MB) |
|---|---|---:|---:|---:|---:|
| blood-mp | `--version` | 15 | 33.4 | 32.8 | 45.3 |
| mpv | `--version` | 15 | 38.3 | 38.6 | 50.7 |
| blood-mp | `--no-config --vo=null --ao=null av://lavfi:testsrc2=duration=2` | 3 | 2048.0 | 97.5 | 61.4 |
| mpv | `--no-config --vo=null --ao=null av://lavfi:testsrc2=duration=2` | 3 | 2065.9 | 165.9 | 71.2 |

Earlier runs in this session showed the same picture within noise (`--version` wall
34–37 ms vs 38–42 ms, max RSS 45–46 MB vs 50–51 MB; playback CPU roughly 95–100 ms vs
160–170 ms). Expect run-to-run variation from CPU frequency scaling and host load.

### Methodology (headless)

- Each sample is spawned directly with `os.posix_spawn`, stdout/stderr sent to `/dev/null`,
  and reaped with `wait4(2)`. Wall time is `time.perf_counter_ns()` around spawn+wait; CPU is
  `ru_utime + ru_stime`; max RSS is `ru_maxrss` (KiB on Linux, reported as MiB, maximum across
  runs). No shell or wrapper process is included.
- `--version`: one discarded warm-up run per binary, then 15 timed runs; wall and CPU are
  medians, RSS is the maximum.
- Playback: 2 s `testsrc2` with `--no-config --vo=null --ao=null`, 3 timed runs per binary
  (no warm-up). Wall is dominated by the 2 s media clock; CPU and RSS are the informative
  columns.
- No display, Wayland compositor, GPU, or audio device is used.

### Caveats (headless)

- **Startup is shared-library loading, not Blood code.** Both binaries link libmpv and load
  FFmpeg/libplacebo at process start; `--version` never uses playback.
- **Same engine underneath.** Decoding, demuxing, filters and output are shared libmpv/FFmpeg
  code; differences in CPU/RSS reflect frontend defaults and event loop, not a different
  decoder.
- **Reference invocation uses mpv defaults.** `blood-mp` applies built-in defaults
  (`load-scripts=no`, `osc=no`, `osd-bar=no`, `terminal=no`, `ytdl=no`, etc.) while
  `mpv --no-config` enables its default frontend features, which likely explains much of
  mpv's higher synthetic playback CPU and RSS. This is "player as invoked", not an isolated
  library benchmark.
- **No GUI or overlay cost.** `vo=null` does not create a window or exercise `gpu-next`,
  libass rasterization or the compositor. Use `scripts/bench-video.sh` for the headless
  real-video path that includes window creation, video output and the ASS controller.
- **Synthetic media only.** `lavfi testsrc2` is not representative of real codecs,
  containers, subtitles, hardware decoding or seek-heavy workloads.
- **Single-host measurements only.** Measured on the shared host above; rerun locally for
  your setup.
