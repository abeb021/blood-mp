#!/usr/bin/env python3
"""Compare two screenshots pixel-by-pixel using only ImageMagick + Python.

Decodes both images to raw 8-bit RGB with `magick` (ImageMagick 7) or
`convert` (ImageMagick 6), then prints the mean absolute error (MAE, 0..1)
and the fraction of pixels whose channel difference is greater than 8/255.
Optional --min-mae / --max-mae thresholds turn the comparison into an
assertion (exit 1 when violated).

Used by scripts/gui-smoke.sh so pause/resume checks tolerate tiny compositor
or capture noise instead of relying on byte-identical PNG files.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys


def decode_rgb(path: str) -> bytes:
    if shutil.which("magick"):
        cmd = ["magick", path]
    elif shutil.which("convert"):
        cmd = ["convert", path]
    else:
        sys.exit("pixdiff: ImageMagick not found (need magick or convert)")
    cmd += ["-alpha", "off", "-depth", "8", "rgb:-"]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if res.returncode != 0:
        msg = res.stderr.decode("utf-8", errors="replace").strip()
        sys.exit(f"pixdiff: failed to decode {path}: {msg}")
    return res.stdout


def main() -> int:
    parser = argparse.ArgumentParser(description="Compare two screenshots by mean absolute error.")
    parser.add_argument("a", help="first image")
    parser.add_argument("b", help="second image")
    parser.add_argument("--min-mae", type=float, default=None, help="fail if MAE is below this")
    parser.add_argument("--max-mae", type=float, default=None, help="fail if MAE is above this")
    args = parser.parse_args()

    a = decode_rgb(args.a)
    b = decode_rgb(args.b)
    if not a or not b:
        sys.exit("pixdiff: decoded an empty image")
    if len(a) != len(b):
        sys.exit(f"pixdiff: image sizes differ ({len(a) // 3} vs {len(b) // 3} pixels)")

    total = 0
    changed = 0
    noise = 8
    for i in range(0, len(a), 3):
        dr = a[i] - b[i]
        if dr < 0:
            dr = -dr
        dg = a[i + 1] - b[i + 1]
        if dg < 0:
            dg = -dg
        db = a[i + 2] - b[i + 2]
        if db < 0:
            db = -db
        total += dr + dg + db
        if dr > noise or dg > noise or db > noise:
            changed += 1

    pixels = len(a) // 3
    mae = total / (len(a) * 255.0)
    changed_frac = changed / pixels
    print(f"mae={mae:.6f} changed_pixels={changed_frac:.4f} pixels={pixels}")

    bad = False
    if args.min_mae is not None and mae < args.min_mae:
        print(f"pixdiff: mae {mae:.6f} < required min {args.min_mae}", file=sys.stderr)
        bad = True
    if args.max_mae is not None and mae > args.max_mae:
        print(f"pixdiff: mae {mae:.6f} > allowed max {args.max_mae}", file=sys.stderr)
        bad = True
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
