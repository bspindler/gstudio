#!/usr/bin/env bash
# Runs the Godot build pinned in ../GODOT_VERSION with the given arguments.
#
#   tools/godot.sh --version
#   tools/godot.sh --path games/getaway            # play
#   tools/godot.sh --path games/getaway --editor   # open the editor
#
# On first use it downloads the build for this machine (macOS or Linux, arm64 or x86_64), checks the zip's
# sha256 against the pin, and unpacks it. The download lives outside the repo, in
# ${GODOT_CACHE_DIR:-$HOME/.cache/getaway-godot}, so every checkout and git worktree shares one copy.
# Set GODOT_CACHE_DIR to put it somewhere else.
#
# The play command above, with nothing after the path, first imports the project if anything in it changed since
# the last import (tools/import.sh). Godot finds scripts through a list it only rebuilds on import, so a game
# started straight after a `git pull` could not find the new ones and came up as a black screen.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pin_file="$here/../GODOT_VERSION"

die() { echo "godot.sh: $*" >&2; exit 1; }

# pin KEY: the value of KEY in GODOT_VERSION. The file is read as data, never sourced.
pin() {
  local value
  value="$(sed -n "s/^$1=//p" "$pin_file" | head -n 1 | tr -d '\r')"
  [ -n "$value" ] || die "$1 is missing from $pin_file"
  printf '%s' "$value"
}

[ -f "$pin_file" ] || die "pin file not found: $pin_file"
version="$(pin GODOT_VERSION)"

case "$(uname -s)" in
  Darwin) os=MACOS ;;
  Linux) os=LINUX ;;
  *) die "unsupported system $(uname -s); Getaway's tools run on macOS and Linux" ;;
esac
case "$(uname -m)" in
  arm64 | aarch64) arch=ARM64 ;;
  x86_64 | amd64) arch=X86_64 ;;
  *) die "unsupported processor $(uname -m)" ;;
esac
url="$(pin "GODOT_${os}_${arch}_URL")"
sha="$(pin "GODOT_${os}_${arch}_SHA256")"

cache="${GODOT_CACHE_DIR:-$HOME/.cache/getaway-godot}"
platform="$(printf '%s-%s' "$os" "$arch" | tr '[:upper:]' '[:lower:]')"
# The checksum is part of the folder name, so a changed pin can never run an old unpacked build.
dest="$cache/$version-$platform-${sha:0:12}"

# The one executable inside an unpacked build, or nothing if there isn't one.
find_binary() {
  if [ "$os" = MACOS ]; then
    local app
    for app in "$dest"/*.app/Contents/MacOS/Godot; do
      [ -x "$app" ] && { printf '%s' "$app"; return; }
    done
  else
    local bin
    for bin in "$dest"/Godot_v*; do
      [ -f "$bin" ] && [ -x "$bin" ] && { printf '%s' "$bin"; return; }
    done
  fi
  return 0
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d ' ' -f 1
  else shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

install() {
  command -v curl >/dev/null 2>&1 || die "curl is needed to download Godot"
  command -v unzip >/dev/null 2>&1 || die "unzip is needed to unpack Godot"
  mkdir -p "$cache"

  # One installer at a time: parallel worktrees and test runs share this cache.
  local lock="$dest.lock" waited=0
  until mkdir "$lock" 2>/dev/null; do
    [ "$waited" -eq 0 ] && echo "godot.sh: another run is installing Godot $version; waiting" >&2
    [ "$waited" -ge 900 ] && die "still locked after 15 minutes. If no other run is installing Godot, remove $lock and try again"
    sleep 2
    waited=$((waited + 2))
  done
  local work="$dest.partial.$$"
  trap 'rm -rf "$work" "$work.zip"; rmdir "$lock" 2>/dev/null || true' EXIT

  if [ -z "$(find_binary)" ]; then
    echo "godot.sh: downloading Godot $version for $platform into $cache" >&2
    curl --fail --location --silent --show-error --retry 3 --output "$work.zip" "$url" \
      || die "download failed: $url"
    local got
    got="$(sha256_of "$work.zip")"
    [ "$got" = "$sha" ] || die "checksum mismatch for $url
  expected $sha
  got      $got
Nothing was installed."
    mkdir -p "$work"
    unzip -q "$work.zip" -d "$work" || die "could not unpack the Godot download"
    rm -rf "$dest" # a leftover without a usable binary
    mv "$work" "$dest"
  fi

  rm -rf "$work" "$work.zip"
  rmdir "$lock" 2>/dev/null || true
  trap - EXIT
}

binary="$(find_binary)"
if [ -z "$binary" ]; then
  install
  binary="$(find_binary)"
  [ -n "$binary" ] || die "Godot $version was unpacked into $dest but has no executable"
fi

# changed_since_import: whether anything in the project is newer than its last import. Folders count too: a new,
# renamed or deleted file changes its folder's date.
changed_since_import() {
  local stamp="$project/.godot/getaway_imported"
  [ ! -f "$stamp" ] || [ -n "$(find "$project" -path "$project/.godot" -prune -o -newer "$stamp" -print -quit)" ]
}

project="$(cd "$here/.." && pwd)"
if [ $# -eq 2 ] && [ "$1" = --path ] && [ "$(cd "$2" 2>/dev/null && pwd)" = "$project" ] && changed_since_import; then
  echo "godot.sh: the game's files changed; importing them first" >&2
  "$here/import.sh"
fi

exec "$binary" "$@"
