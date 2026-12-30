#!/usr/bin/env bash
# Build a macOS arm64 release tarball for blood-mp.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$script_dir/.." && pwd)"

binary=""
version=""
out="dist"
workdir=""

usage() {
  cat <<'EOF'
Usage: scripts/release-macos [options] [BINARY]

Build macOS arm64 release artifacts into OUT (default: dist):
  blood-mp-<version>-macos-arm64.tar.gz

The tarball contains bin/blood-mp and docs. It links libmpv from Homebrew
(/opt/homebrew/lib); users install mpv first with `brew install mpv`.

Options:
  --binary PATH          Built blood-mp binary (default: build/blood-mp)
  --version VERSION      Release version without leading "v" (default: package.blood)
  --out DIR              Output directory (default: dist)
  -h, --help             Show this help
EOF
}

die() { printf 'release-macos: error: %s\n' "$*" >&2; exit 1; }

cleanup() {
  if [ -n "${workdir:-}" ] && [ -d "$workdir" ]; then
    rm -rf "$workdir"
  fi
}
trap cleanup EXIT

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
    --version)
      [ $# -ge 2 ] || die "--version requires a value"
      version="$2"
      shift 2
      ;;
    --version=*)
      version="${1#*=}"
      shift
      ;;
    --out)
      [ $# -ge 2 ] || die "--out requires a directory"
      out="$2"
      shift 2
      ;;
    --out=*)
      out="${1#*=}"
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

[ "$(uname -s)" = "Darwin" ] || die "this script builds macOS artifacts on macOS (host: $(uname -s))"
[ "$(uname -m)" = "arm64" ] || die "only macOS arm64 artifacts are built by this script (host: $(uname -m))"

pkg_version="$(sed -n 's/.*version: "\([^"]*\)".*/\1/p' "$root/package.blood" | head -n1)"
[ -n "$pkg_version" ] || die "could not read version from $root/package.blood"
if [ -z "$version" ]; then
  version="$pkg_version"
else
  version="${version#v}"
fi
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$ ]]; then
  die "invalid version: $version"
fi

if [ -z "$binary" ]; then
  binary="$root/build/blood-mp"
fi
case "$binary" in
  /*) ;;
  *) binary="$PWD/$binary" ;;
esac
[ -f "$binary" ] || die "binary not found: $binary"
[ -x "$binary" ] || die "binary is not executable: $binary"

mkdir -p "$out" || die "could not create output directory: $out"
out="$(cd "$out" && pwd)"

tarball_name="blood-mp-${version}-macos-arm64.tar.gz"
rm -f "$out/$tarball_name"

workdir="$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-release-macos.XXXXXX")"
pkgdir_name="blood-mp-${version}"
pkgdir="$workdir/$pkgdir_name"
mkdir -p "$pkgdir/bin" "$pkgdir/share/doc/blood-mp"
install -m 755 "$binary" "$pkgdir/bin/blood-mp"
for doc in LICENSE README.md CHANGELOG.md; do
  install -m 644 "$root/$doc" "$pkgdir/share/doc/blood-mp/$doc"
done
cat > "$pkgdir/README-macos.txt" <<README
blood-mp ${version} for macOS arm64 (Apple silicon, macOS 15 or newer)

Requires mpv (libmpv) from Homebrew:
  brew install mpv

Run directly:
  ./bin/blood-mp film.mkv

Or install the binary on PATH:
  install -m 755 bin/blood-mp /usr/local/bin/blood-mp

Config directory: ~/Library/Application Support/blood-mp
Resume positions: ~/Library/Application Support/blood-mp/resume.tsv
README
chmod 644 "$pkgdir/README-macos.txt"
COPYFILE_DISABLE=1 tar -cf - -C "$workdir" "$pkgdir_name" | gzip -n -9 > "$out/$tarball_name"

printf 'release-macos: wrote %s\n' "$out/$tarball_name"
