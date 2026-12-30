#!/usr/bin/env bash
# Report the built binary size and ELF section breakdown, and enforce a size budget.
#
# Usage:
#   scripts/check-size.sh [options] [BINARY]
#
# Options:
#   --binary PATH        Binary to check (default: <repo>/build/blood-mp)
#   --max-bytes N        Maximum allowed file size in bytes (default: BLOOD_MP_MAX_BYTES
#                        or 1572864, i.e. 1.5 MiB)
#   -h, --help           Show this help
#
# Exits 0 when the binary is within budget, 1 when it exceeds the budget, and 2 for
# missing/unreadable binaries or invalid arguments. Section reporting uses GNU `size -A`
# when available (Linux ELF); other platforms still get the file-size budget check.
set -euo pipefail

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

DEFAULT_MAX_BYTES=1572864

usage() {
  cat <<'EOF'
Usage: scripts/check-size.sh [options] [BINARY]

Report binary file size and (on ELF with binutils `size`) section sizes, and fail when
the binary exceeds the size budget.

Options:
  --binary PATH        Binary to check (default: build/blood-mp)
  --max-bytes N        Maximum allowed file size in bytes
                       (default: BLOOD_MP_MAX_BYTES or 1572864 bytes = 1.5 MiB)
  -h, --help           Show this help

Exit codes: 0 within budget, 1 over budget, 2 invalid arguments or unreadable binary.
EOF
}

die() { printf 'check-size: error: %s\n' "$*" >&2; exit 2; }

binary=""
max_bytes="${BLOOD_MP_MAX_BYTES:-$DEFAULT_MAX_BYTES}"

while [ $# -gt 0 ]; do
  case "$1" in
    --binary)
      [ $# -ge 2 ] || die "--binary requires a path"
      binary="$2"
      shift 2
      ;;
    --binary=*)
      binary="${1#*=}"
      shift
      ;;
    --max-bytes)
      [ $# -ge 2 ] || die "--max-bytes requires a value"
      max_bytes="$2"
      shift 2
      ;;
    --max-bytes=*)
      max_bytes="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      while [ $# -gt 0 ]; do
        [ -z "$binary" ] || die "unexpected argument: $1"
        binary="$1"
        shift
      done
      ;;
    -*)
      die "unknown option: $1 (try --help)"
      ;;
    *)
      [ -z "$binary" ] || die "unexpected argument: $1"
      binary="$1"
      shift
      ;;
  esac
done

if [ -z "$binary" ]; then
  binary="$ROOT/build/blood-mp"
fi

[ -f "$binary" ] || die "binary not found: $binary"
[ -r "$binary" ] || die "binary is not readable: $binary"

case "$max_bytes" in
  ''|*[!0-9]*) die "invalid --max-bytes value: '$max_bytes' (expected a positive integer)" ;;
esac
# Strip leading zeros and reject zero.
max_bytes=$((10#$max_bytes))
[ "$max_bytes" -gt 0 ] || die "--max-bytes must be greater than zero"

bytes=$(wc -c <"$binary" | tr -d '[:space:]')
case "$bytes" in
  ''|*[!0-9]*) die "could not determine file size: $binary" ;;
esac

human() {
  awk -v b="$1" -v div="$2" -v fmt="$3" 'BEGIN { printf fmt, b / div }'
}

used_pct=$(awk -v b="$bytes" -v m="$max_bytes" 'BEGIN { printf "%.1f", (b * 100.0) / m }')
size_kib=$(human "$bytes" 1024 '%.1f')
size_mib=$(human "$bytes" 1048576 '%.2f')
budget_kib=$(human "$max_bytes" 1024 '%.1f')
budget_mib=$(human "$max_bytes" 1048576 '%.2f')

printf 'check-size: binary: %s\n' "$binary"
printf 'check-size: size: %s bytes (%s KiB, %s MiB)\n' "$bytes" "$size_kib" "$size_mib"
printf 'check-size: budget: %s bytes (%s KiB, %s MiB), %s%% used\n' \
  "$max_bytes" "$budget_kib" "$budget_mib" "$used_pct"

if [ "$bytes" -le "$max_bytes" ]; then
  headroom=$((max_bytes - bytes))
  headroom_kib=$(human "$headroom" 1024 '%.1f')
  printf 'check-size: headroom: %s bytes (%s KiB)\n' "$headroom" "$headroom_kib"
else
  overage=$((bytes - max_bytes))
  overage_kib=$(human "$overage" 1024 '%.1f')
  printf 'check-size: over budget by: %s bytes (%s KiB)\n' "$overage" "$overage_kib"
fi

if command -v size >/dev/null 2>&1 && size -A "$binary" >/dev/null 2>&1; then
  printf 'check-size: sections (largest first):\n'
  printf '  %10s    %6s  %s\n' "bytes" "share" "section"
  size -A "$binary" 2>/dev/null |
    awk 'NR > 2 && $1 != "Total" && $2 ~ /^[0-9]+$/ && $2 > 0 { print $2 "\t" $1 }' |
    sort -t $'\t' -k1,1nr |
    awk -v total="$bytes" '{
      printf "  %10d B  %6.2f%%  %s\n", $1, ($1 * 100.0) / total, $2
    }'
else
  printf 'check-size: sections: unavailable (needs GNU binutils size -A on an ELF binary)\n'
fi

if [ "$bytes" -gt "$max_bytes" ]; then
  printf 'check-size: error: %s exceeds size budget by %s bytes (%s KiB)\n' \
    "$binary" "$overage" "$overage_kib" >&2
  exit 1
fi

printf 'check-size: OK: within size budget\n'
