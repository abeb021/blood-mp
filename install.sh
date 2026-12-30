#!/usr/bin/env bash
# Install or uninstall a prebuilt blood-mp release on Linux x86_64.
set -euo pipefail

DEFAULT_VERSION="0.2.0"
REPO_URL="https://github.com/abeb021/blood-mp"

usage() {
  cat <<'EOF'
Usage: install.sh [options]

Install a prebuilt blood-mp release (Linux x86_64).

Options:
  --version VER            Release version (default: 0.2.0; a leading "v" is accepted)
  --prefix DIR             Install prefix (default: $HOME/.local)
  --local-tarball PATH     Install from a local release tarball instead of downloading
  --local-sha256sums PATH  SHA256SUMS file for --local-tarball (also spelled --file PATH)
  --uninstall              Remove the installed binary, desktop entry, icon and docs
  -h, --help               Show this help

Environment:
  BLOOD_MP_BASE_URL        Override the release download base URL, for example
                           file:///path/to/dist or https://example.com/v0.2.0
                           (BLOOD_MP_RELEASE_URL is accepted as an alias)
  XDG_DATA_HOME            Data dir for desktop entry and icon (default: ~/.local/share)

The tarball requires a system libmpv.so.2 at runtime. The self-contained AppImage release
bundles libmpv and its non-glibc dependencies; download
blood-mp-<version>-x86_64.AppImage from the GitHub release page instead if needed.
EOF
}

die() { printf 'install.sh: error: %s\n' "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }

version="$DEFAULT_VERSION"
prefix=""
uninstall=0
local_tarball=""
local_sha256sums=""
base_url="${BLOOD_MP_BASE_URL:-${BLOOD_MP_RELEASE_URL:-}}"

while [ $# -gt 0 ]; do
  case "$1" in
    --version)
      [ $# -ge 2 ] || die "--version requires a value"
      version="$2"
      shift 2
      ;;
    --version=*)
      version="${1#*=}"
      shift
      ;;
    --prefix)
      [ $# -ge 2 ] || die "--prefix requires a directory"
      prefix="$2"
      shift 2
      ;;
    --prefix=*)
      prefix="${1#*=}"
      shift
      ;;
    --local-tarball|--file)
      [ $# -ge 2 ] || die "$1 requires a path"
      local_tarball="$2"
      shift 2
      ;;
    --local-tarball=*|--file=*)
      local_tarball="${1#*=}"
      shift
      ;;
    --local-sha256sums)
      [ $# -ge 2 ] || die "--local-sha256sums requires a path"
      local_sha256sums="$2"
      shift 2
      ;;
    --local-sha256sums=*)
      local_sha256sums="${1#*=}"
      shift
      ;;
    --uninstall)
      uninstall=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1 (try --help)"
      ;;
  esac
done

if [ -z "$prefix" ]; then
  [ -n "${HOME:-}" ] || die "HOME is not set; pass --prefix DIR"
  prefix="$HOME/.local"
fi
# Expand a literal leading ~ or ~/ passed as (quoted) --prefix value.
# shellcheck disable=SC2088
case "$prefix" in
  "~")
    [ -n "${HOME:-}" ] || die "HOME is not set; pass --prefix DIR"
    prefix="$HOME"
    ;;
  "~/"*)
    [ -n "${HOME:-}" ] || die "HOME is not set; pass --prefix DIR"
    prefix="$HOME/${prefix#~/}"
    ;;
esac
[ -n "$prefix" ] || die "--prefix must not be empty"
case "$prefix" in
  /*) ;;
  *) prefix="$PWD/$prefix" ;;
esac

if [ -z "${XDG_DATA_HOME:-}" ]; then
  [ -n "${HOME:-}" ] || die "HOME is not set and XDG_DATA_HOME is unset"
  data_home="$HOME/.local/share"
else
  data_home="$XDG_DATA_HOME"
fi

refresh_desktop_caches() {
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$data_home/applications" >/dev/null 2>&1 || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f "$data_home/icons/hicolor" >/dev/null 2>&1 || true
  fi
}

if [ "$uninstall" -eq 1 ]; then
  bin_dest="$prefix/bin/blood-mp"
  desktop_dest="$data_home/applications/blood-mp.desktop"
  icon_dest="$data_home/icons/hicolor/scalable/apps/blood-mp.svg"
  doc_dest="$prefix/share/doc/blood-mp"
  rm -f "$bin_dest" "$desktop_dest" "$icon_dest" \
    "$doc_dest/LICENSE" "$doc_dest/README.md" "$doc_dest/CHANGELOG.md"
  rmdir "$doc_dest" 2>/dev/null || true
  refresh_desktop_caches
  info "Removed blood-mp from $prefix and $data_home"
  exit 0
fi

version="${version#v}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$ ]]; then
  die "invalid version: $version"
fi

tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/blood-mp-install.XXXXXX")"
cleanup() { rm -rf "$tmpdir"; }
trap cleanup EXIT

fetch() {
  local url="$1" dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL -o "$dest" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -q -O "$dest" "$url"
  else
    die "curl or wget is required to download release files"
  fi
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    return 1
  fi
}

verify_sha256() {
  local file="$1" sums="$2" name="$3" expected actual
  [ -f "$sums" ] || die "checksum file not found: $sums"
  expected="$(awk -v n="$name" '$2 == n || $2 == "*" n { print $1; exit }' "$sums")"
  [ -n "$expected" ] || die "no checksum entry for $name in $sums"
  expected="${expected,,}"
  case "$expected" in
    *[!0-9a-f]*|'')
      die "malformed checksum for $name in $sums"
      ;;
  esac
  [ "${#expected}" -eq 64 ] || die "malformed checksum for $name in $sums"
  if actual="$(sha256_of "$file")"; then
    actual="${actual,,}"
    [ "$actual" = "$expected" ] \
      || die "SHA-256 mismatch for $name: expected $expected, got $actual"
    info "Verified SHA-256 for $name"
  else
    printf 'install.sh: warning: neither sha256sum nor shasum found; skipping checksum verification\n' >&2
  fi
}

tarball=""
sums=""
if [ -n "$local_tarball" ]; then
  [ -f "$local_tarball" ] || die "local tarball not found: $local_tarball"
  tarball="$local_tarball"
  artifact_name="$(basename "$tarball")"
  if [ -n "$local_sha256sums" ]; then
    sums="$local_sha256sums"
  elif [ -f "$(dirname "$tarball")/SHA256SUMS" ]; then
    sums="$(dirname "$tarball")/SHA256SUMS"
  fi
  if [ -n "$sums" ]; then
    verify_sha256 "$tarball" "$sums" "$artifact_name"
  else
    printf 'install.sh: warning: no SHA256SUMS provided for local tarball; skipping checksum verification\n' >&2
  fi
else
  artifact_name="blood-mp-${version}-x86_64-linux.tar.gz"
  if [ -z "$base_url" ]; then
    base_url="$REPO_URL/releases/download/v${version}"
  fi
  base_url="${base_url%/}"
  tarball="$tmpdir/$artifact_name"
  sums="$tmpdir/SHA256SUMS"
  info "Downloading $base_url/$artifact_name"
  fetch "$base_url/$artifact_name" "$tarball" || die "failed to download $base_url/$artifact_name"
  fetch "$base_url/SHA256SUMS" "$sums" || die "failed to download $base_url/SHA256SUMS"
  verify_sha256 "$tarball" "$sums" "$artifact_name"
fi

extract_dir="$tmpdir/extract"
mkdir -p "$extract_dir"
tar -xzf "$tarball" -C "$extract_dir" || die "failed to extract $tarball"

bin_src="$extract_dir/blood-mp-${version}/bin/blood-mp"
if [ ! -f "$bin_src" ]; then
  bin_src="$(find "$extract_dir" -type f -path '*/bin/blood-mp' -print -quit)"
fi
if [ -z "$bin_src" ] || [ ! -f "$bin_src" ]; then
  die "tarball does not contain bin/blood-mp"
fi
pkg_root="$(cd "$(dirname "$bin_src")/.." && pwd)"
desktop_src="$pkg_root/share/applications/blood-mp.desktop"
icon_src="$pkg_root/share/icons/hicolor/scalable/apps/blood-mp.svg"
doc_src="$pkg_root/share/doc/blood-mp"
[ -f "$desktop_src" ] || die "tarball is missing share/applications/blood-mp.desktop"
[ -f "$icon_src" ] || die "tarball is missing share/icons/hicolor/scalable/apps/blood-mp.svg"

# Escape an Exec argument per the XDG Desktop Entry spec: quote it, escape reserved
# characters, and double literal '%' so it is not expanded as a field code.
desktop_exec_arg() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//\`/\\\`}"
  value="${value//\$/\\\$}"
  value="${value//%/%%}"
  printf '"%s"' "$value"
}

desktop_string_value() {
  local value="$1"
  value="${value//\\/\\\\}"
  printf '%s' "$value"
}

bin_dest="$prefix/bin/blood-mp"
desktop_dir="$data_home/applications"
icon_dir="$data_home/icons/hicolor/scalable/apps"
desktop_dest="$desktop_dir/blood-mp.desktop"
icon_dest="$icon_dir/blood-mp.svg"
doc_dest="$prefix/share/doc/blood-mp"

mkdir -p "$prefix/bin" "$desktop_dir" "$icon_dir" "$doc_dest" \
  || die "failed to create install directories (check permissions for $prefix and $data_home)"

exec_arg="$(desktop_exec_arg "$bin_dest") %U"
try_exec="$(desktop_string_value "$bin_dest")"
desktop_tmp="$tmpdir/blood-mp.desktop"
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    Exec=*) printf 'Exec=%s\n' "$exec_arg" ;;
    TryExec=*) printf 'TryExec=%s\n' "$try_exec" ;;
    *) printf '%s\n' "$line" ;;
  esac
done < "$desktop_src" > "$desktop_tmp"

install -m 755 "$bin_src" "$bin_dest" || die "failed to install $bin_dest"
install -m 644 "$desktop_tmp" "$desktop_dest" || die "failed to install $desktop_dest"
install -m 644 "$icon_src" "$icon_dest" || die "failed to install $icon_dest"
for doc in LICENSE README.md CHANGELOG.md; do
  if [ -f "$doc_src/$doc" ]; then
    install -m 644 "$doc_src/$doc" "$doc_dest/$doc" || die "failed to install $doc"
  fi
done

if command -v desktop-file-validate >/dev/null 2>&1; then
  desktop-file-validate "$desktop_dest" \
    || printf 'install.sh: warning: desktop-file-validate reported issues for %s\n' "$desktop_dest" >&2
fi
refresh_desktop_caches

info ""
info "Installed blood-mp $version"
info "  binary:  $bin_dest"
info "  desktop: $desktop_dest"
info "  icon:    $icon_dest"
info "  docs:    $doc_dest"
info ""
info "Note: this tarball build requires libmpv.so.2 at runtime; install libmpv from your"
info "distribution (or use Nix). For a self-contained binary that bundles libmpv, download"
info "the AppImage instead:"
info "  $REPO_URL/releases/download/v$version/blood-mp-$version-x86_64.AppImage"
case ":${PATH:-}:" in
  *":$prefix/bin:"*) ;;
  *) info "Add $prefix/bin to PATH to run 'blood-mp' from a shell." ;;
esac
