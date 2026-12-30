#!/usr/bin/env bash
# Headless CLI/config path integration checks for a built blood-mp binary.
#
# Usage:
#   scripts/cli-checks.sh [BINARY]
#   BIN=build/blood-mp scripts/cli-checks.sh
#
# Verifies the real binary end to end with private temp config/state dirs and
# --vo=null --ao=null (no display, audio device or user session touched):
#   - an explicit --config-dir with spaces/& loads config.conf and reports a parse error (2)
#   - --no-config overrides --config-dir and still plays a short lavfi clip (0)
#   - --config-dir= (empty) and a missing --config-dir value exit 2 with the CLI error
#   - the --config-dir=--strange literal form loads that relative directory
#   - a relative XDG_CONFIG_HOME is ignored in favor of the HOME default config dir
#
# Exit codes: 0 all checks pass, 1 check failed, 2 missing binary.
set -euo pipefail

CDPATH=''
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

BIN_ARG=${1:-${BIN:-$ROOT/build/blood-mp}}
BIN_PATH=$(command -v "$BIN_ARG" 2>/dev/null || true)
if [ -z "$BIN_PATH" ]; then
  printf 'cli-checks: blood-mp binary not found/executable: %s\n' "$BIN_ARG" >&2
  printf 'Build it first: scripts/dev build (or blood build --release --opt=z --lto=full --strip-blame -o build/blood-mp)\n' >&2
  exit 2
fi
case "$BIN_PATH" in
  /*) ;;
  *) BIN_PATH="$PWD/$BIN_PATH" ;;
esac

WORK=$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-cli.XXXXXX")
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

mkdir -p "$WORK/home" "$WORK/state"
export HOME="$WORK/home"
export XDG_STATE_HOME="$WORK/state"
unset XDG_CONFIG_HOME DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS

run_bin() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 20 "$BIN_PATH" "$@"
  else
    "$BIN_PATH" "$@"
  fi
}

fail() {
  printf 'cli-checks: FAIL: %s\n' "$*" >&2
  if [ -s "$WORK/stderr" ]; then
    printf 'cli-checks: stderr was:\n' >&2
    sed 's/^/  /' "$WORK/stderr" >&2
  fi
  exit 1
}

expect_rc() {
  local label="$1" want="$2" rc=0
  shift 2
  run_bin "$@" >"$WORK/stdout" 2>"$WORK/stderr" || rc=$?
  [ "$rc" -eq "$want" ] || fail "$label: exit code $rc, expected $want"
}

expect_stderr() {
  local label="$1" needle="$2"
  grep -F -- "$needle" "$WORK/stderr" >/dev/null || fail "$label: stderr missing: $needle"
}

cfg_dir="$WORK/config dir & more"
mkdir -p "$cfg_dir"
printf 'broken line\n' >"$cfg_dir/config.conf"

expect_rc "config-dir with spaces" 2 --config-dir "$cfg_dir" --vo=null --ao=null
expect_stderr "config-dir with spaces" "$cfg_dir/config.conf"
printf 'cli-checks: PASS: explicit --config-dir with spaces loads and reports config errors\n'

expect_rc "--no-config overrides --config-dir" 0 --no-config --config-dir "$cfg_dir" \
  --vo=null --ao=null 'av://lavfi:sine=duration=0.1'
printf 'cli-checks: PASS: --no-config ignores --config-dir and plays headless lavfi\n'

expect_rc "empty --config-dir=" 2 --config-dir=
expect_stderr "empty --config-dir=" "--config-dir needs a non-empty value"
printf 'cli-checks: PASS: --config-dir= is rejected with exit code 2\n'

expect_rc "missing --config-dir value" 2 --config-dir --no-config
expect_stderr "missing --config-dir value" "--config-dir needs a value"
printf 'cli-checks: PASS: missing --config-dir value is rejected with exit code 2\n'

mkdir -p "$WORK/--strange"
printf 'broken line\n' >"$WORK/--strange/config.conf"
rc=0
( cd "$WORK" && run_bin --config-dir=--strange --vo=null --ao=null ) \
  >"$WORK/stdout" 2>"$WORK/stderr" || rc=$?
[ "$rc" -eq 2 ] || fail "--config-dir=--strange: exit code $rc, expected 2"
expect_stderr "--config-dir=--strange" "--strange/config.conf"
printf 'cli-checks: PASS: --config-dir=--strange literal value is accepted\n'

mkdir -p "$WORK/home/.config/blood-mp"
printf 'broken line\n' >"$WORK/home/.config/blood-mp/config.conf"
rc=0
( export XDG_CONFIG_HOME=relative/path; run_bin --vo=null --ao=null ) \
  >"$WORK/stdout" 2>"$WORK/stderr" || rc=$?
[ "$rc" -eq 2 ] || fail "relative XDG_CONFIG_HOME: exit code $rc, expected 2"
expect_stderr "relative XDG_CONFIG_HOME" "$WORK/home/.config/blood-mp/config.conf"
printf 'cli-checks: PASS: relative XDG_CONFIG_HOME falls back to HOME config dir\n'

printf 'cli-checks: all checks passed\n'
